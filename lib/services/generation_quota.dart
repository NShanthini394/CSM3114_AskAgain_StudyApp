import 'dart:math' as math;

import 'package:timezone/timezone.dart' as tz;

/// Exception representing a temporary cooldown after Gemini reports an
/// exhausted per-minute, daily, or project-level quota.
class GenerationQuotaPause implements Exception {
  const GenerationQuotaPause(this.reason, this.until);

  final String reason;
  final DateTime until;

  static final _dailyPattern = RegExp(
    r'per[ _-]?day|daily',
    caseSensitive: false,
  );
  static final _minutePattern = RegExp(
    r'per[ _-]?minute',
    caseSensitive: false,
  );
  static final _retryDelayPattern = RegExp(
    r'(?:retry in\s+|retryDelay["\s:]+)(?:(\d+)h)?(?:(\d+)m)?(\d+(?:\.\d+)?)s',
    caseSensitive: false,
  );

  /// Parses a provider error [message] to infer the exhausted quota dimension
  /// and compute the earliest safe retry timestamp relative to [now].
  static GenerationQuotaPause fromMessage(String message, DateTime now) {
    final isDaily = _dailyPattern.hasMatch(message);
    final isMinute = _minutePattern.hasMatch(message);
    final retrySeconds = _parseRetrySeconds(message);

    var until = now.add(Duration(seconds: math.max(1, retrySeconds ?? 60)));
    if (isDaily) {
      // Gemini daily quotas reset at midnight Pacific time.
      final reset = _nextPacificMidnight(now);
      if (reset.isAfter(until) || retrySeconds == null) {
        until = reset;
      }
    }

    final reason = isDaily
        ? 'Gemini reached the project’s daily limit.'
        : isMinute
        ? 'Gemini reached a per-minute limit.'
        : 'Gemini limited requests for this project.';

    return GenerationQuotaPause(reason, until);
  }

  @override
  String toString() {
    final stamp = until.toLocal().toString().substring(0, 16);
    return '$reason Try again from $stamp (phone time).';
  }

  static int? _parseRetrySeconds(String message) {
    final match = _retryDelayPattern.firstMatch(message);
    if (match == null) return null;

    final hours = int.tryParse(match[1] ?? '') ?? 0;
    final minutes = int.tryParse(match[2] ?? '') ?? 0;
    final seconds = double.parse(match[3]!).ceil();
    return hours * 3600 + minutes * 60 + seconds;
  }

  static tz.TZDateTime _nextPacificMidnight(DateTime now) {
    final pacific = tz.getLocation('America/Los_Angeles');
    final localTime = tz.TZDateTime.from(now, pacific);
    return tz.TZDateTime(
      pacific,
      localTime.year,
      localTime.month,
      localTime.day + 1,
    );
  }
}
