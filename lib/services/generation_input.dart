import 'dart:math' as math;

const _maxCharactersPerPage = 4000;
const _maxCharactersPerBatch = 24000;
const _questionsPerBatch = 8;

const _networkErrorIndicators = [
  'socketexception',
  'httpexception',
  'clientexception',
  'networkerror',
  'network request failed',
  'could not connect',
  'failed host lookup',
  'network is unreachable',
  'no internet',
  'internet connection',
  'unable to resolve host',
  'connection refused',
  'connection reset',
  'connection closed',
  'connection abort',
  'connection timed out',
  'dns',
];

final _quotaErrorPattern = RegExp(
  r'quota|rate.?limit|resource.?exhausted|\b429\b',
  caseSensitive: false,
);
final _overloadTextPattern = RegExp(
  r'overloaded|high demand|temporarily unavailable|service unavailable',
  caseSensitive: false,
);
final _overloadStatusPattern = RegExp(r'Server Error \[(500|502|503|504)\]');
final _transientStatusPattern = RegExp(r'Server Error \[(502|503|504)\]');
final _modelUnavailablePattern = RegExp(
  r'\b404\b|not found|not supported|does not exist|no longer available|deprecated',
  caseSensitive: false,
);

/// Callback invoked for each model attempt inside [runWithModelFallback].
typedef ModelAttempt<T> = Future<T> Function(String model);

// --- Request Planning & Page Excerpting ---

/// Plans the number of AI calls needed based on bounded source text and output
/// count. Short slide pages can share one call without increasing the existing
/// per-request text budget.
int plannedGenerationCalls(Map<int, String> pages, int questions) {
  if (pages.isEmpty || questions <= 0) return 0;

  final characters = pages.values.fold<int>(
    0,
    (sum, page) => sum + math.min(_maxCharactersPerPage, page.length),
  );
  return math.min(
    questions,
    math.max(
      (characters / _maxCharactersPerBatch).ceil(),
      (questions / _questionsPerBatch).ceil(),
    ),
  );
}

/// Keeps a single Gemini request small even when PDF extraction returns a
/// very dense page. Short pages are sent without changes.
Map<int, String> prepareGenerationPages(Map<int, String> pages) {
  if (pages.isEmpty) return {};

  final perPage = math.min(
    _maxCharactersPerPage,
    _maxCharactersPerBatch ~/ pages.length,
  );
  return pages.map((number, text) => MapEntry(number, _excerpt(text, perPage)));
}

// --- Failure Classification ---

/// Returns true for transient failures (network drops, timeouts, 5xx errors,
/// or provider overload) that are safe to retry automatically.
bool isTemporaryGenerationFailure(Object error) {
  final message = error.toString();
  return isNetworkGenerationFailure(error) ||
      message.contains('TimeoutException') ||
      _transientStatusPattern.hasMatch(message) ||
      isGenerationOverloaded(error);
}

/// Returns true for errors that normally mean the device cannot reach
/// Firebase/Gemini.
///
/// Do not depend on a connectivity plugin here: a device can be connected to
/// Wi-Fi while the route to the service is unavailable. The request itself is
/// the most reliable connectivity check.
bool isNetworkGenerationFailure(Object error) {
  final message = error.toString().toLowerCase();
  return _networkErrorIndicators.any(message.contains);
}

/// Returns true when the provider reports capacity overload / high demand /
/// temporary unavailability, with or without an explicit HTTP status code.
bool isGenerationOverloaded(Object error) {
  final message = error.toString();
  // Quota exhaustion must be handled as a cooldown pause, not capacity overload.
  if (_quotaErrorPattern.hasMatch(message)) {
    return false;
  }
  return _overloadTextPattern.hasMatch(message) ||
      _overloadStatusPattern.hasMatch(message);
}

/// Returns true when the current model cannot serve the request (overloaded or
/// unavailable/not found) and another model in the fallback chain should be
/// tried.
bool isModelUnavailableForFallback(Object error) {
  final message = error.toString();
  return isGenerationOverloaded(error) ||
      _modelUnavailablePattern.hasMatch(message);
}

// --- Model Fallback & Retry ---

/// Computes the backoff wait duration between retry passes.
Duration retryBackoffDelay(int pass) =>
    Duration(seconds: pass == 0 ? 10 : math.min(30, 15 * (pass + 1)));

/// Executes an AI request across an ordered list of [models], falling back
/// immediately on model overload/unavailability and retrying with backoff on
/// transient failures.
Future<T> runWithModelFallback<T>({
  required List<String> models,
  required ModelAttempt<T> run,
  required Future<void> Function(Duration delay) wait,
  void Function(String model, int pass, bool usingFallback)? onAttempt,
  int maxPasses = 2,
}) async {
  assert(models.isNotEmpty);
  Object? lastError;
  StackTrace? lastStack;

  for (var pass = 0; pass < maxPasses; pass++) {
    for (var modelIndex = 0; modelIndex < models.length; modelIndex++) {
      final model = models[modelIndex];
      onAttempt?.call(model, pass, modelIndex > 0);

      try {
        return await run(model);
      } catch (error, stack) {
        lastError = error;
        lastStack = stack;

        if (isModelUnavailableForFallback(error)) {
          if (modelIndex + 1 < models.length) {
            await wait(Duration(seconds: pass == 0 ? 2 : 5));
            continue;
          }
          if (pass + 1 < maxPasses) {
            await wait(retryBackoffDelay(pass));
            break;
          }
          Error.throwWithStackTrace(error, stack);
        }

        if (isTemporaryGenerationFailure(error) && pass + 1 < maxPasses) {
          await wait(retryBackoffDelay(pass));
          break;
        }

        rethrow;
      }
    }
  }

  if (lastError != null && lastStack != null) {
    Error.throwWithStackTrace(lastError, lastStack);
  }
  throw StateError('AI generation retry loop exited unexpectedly.');
}

// --- User-Facing Error Messages ---

/// Translates a generation failure into an actionable, user-facing message.
String generationFailureMessage(Object error) {
  if (isNetworkGenerationFailure(error)) {
    return 'No internet connection was available while generating questions. '
        'Any completed batches are saved. Reconnect and tap Retry to continue '
        'from the unfinished batch.';
  }
  if (isGenerationOverloaded(error)) {
    return 'Google’s AI service is busy, even after automatic retries and '
        'backup models. This is a server-capacity problem, not a PDF or '
        'daily-quota error. Completed batches are saved. Close this popup and '
        'retry later.';
  }
  if (isTemporaryGenerationFailure(error)) {
    return 'Gemini could not finish this batch after automatic retries. '
        'Completed batches are saved. Tap Retry later to continue, '
        'or select a shorter page range for a new document.';
  }
  return error.toString().replaceFirst(
    RegExp(r'^Bad state: |^Exception: '),
    '',
  );
}

// --- Private Helpers ---

/// Samples the beginning, middle, and end of an oversized page so key context
/// is retained within the per-page character limit.
String _excerpt(String text, int limit) {
  if (text.length <= limit) return text;
  final width = (limit - 6) ~/ 3;
  if (width <= 0) return text.substring(0, limit);
  final middle = (text.length - width) ~/ 2;
  return '${text.substring(0, width)}\n…\n'
      '${text.substring(middle, middle + width)}\n…\n'
      '${text.substring(text.length - width)}';
}
