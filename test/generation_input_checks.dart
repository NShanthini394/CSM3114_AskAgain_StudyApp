// Standalone checks for generation input page budgeting, transient failure
// classification, and model fallback execution.

import 'dart:io';

import 'package:askagain/services/generation_input.dart';

Future<void> main() async {
  void check(bool passed, String label) {
    if (!passed) throw StateError(label);
    stdout.writeln('PASS $label');
  }

  // --- Page Budgeting ---
  final shortPages = {2: 'A short page with a precise source quote.'};
  check(
    prepareGenerationPages(shortPages)[2] == shortPages[2],
    'Short source pages remain intact',
  );

  final densePage = 'A' * 6000 + 'B' * 6000 + 'C' * 6000;
  final preparedPages = prepareGenerationPages({
    for (var i = 1; i <= 6; i++) i: densePage,
  });
  check(
    preparedPages.length == 6 &&
        preparedPages.values.every(
          (page) =>
              page.length <= 4000 &&
              page.startsWith('A') &&
              page.contains('B') &&
              page.endsWith('C'),
        ),
    'Dense pages stay within the request budget and cover their full span',
  );
  check(
    preparedPages.values.fold(0, (sum, page) => sum + page.length) <= 24000,
    'A batch has a bounded text payload',
  );

  // --- Failure Classification & Messaging ---
  check(
    isTemporaryGenerationFailure(
          'FirebaseAIException: Server Error [503]: unavailable',
        ) &&
        isGenerationOverloaded(
          'Gemini Developer API is overloaded. Please try again later.',
        ) &&
        isTemporaryGenerationFailure(
          'Gemini Developer API is overloaded. Please try again later.',
        ) &&
        isTemporaryGenerationFailure('TimeoutException after 0:03:00') &&
        isTemporaryGenerationFailure(
          'SocketException: Failed host lookup: api.google.com',
        ) &&
        !isTemporaryGenerationFailure('Quota exceeded for free tier') &&
        !isGenerationOverloaded('Quota exceeded for free tier') &&
        !isTemporaryGenerationFailure('Server Error [429]'),
    'Only transient failures receive an automatic retry',
  );
  const offlineError = 'SocketException: Failed host lookup: api.google.com';
  check(
    generationFailureMessage(offlineError).contains('No internet connection') &&
        generationFailureMessage(offlineError)
            .contains('completed batches are saved'),
    'Offline failures explain checkpointed progress and retry',
  );

  // --- Model Fallback Chain ---
  final overloadTriedModels = <String>[];
  final overloadResult = await runWithModelFallback<String>(
    models: const ['primary-model', 'backup-model', 'lite-model'],
    wait: (_) async {},
    run: (model) async {
      overloadTriedModels.add(model);
      if (model == 'primary-model') {
        throw StateError(
          'Gemini Developer API is overloaded. Please try again later.',
        );
      }
      return 'ok:$model';
    },
  );
  check(
    overloadResult == 'ok:backup-model' &&
        overloadTriedModels.length == 2 &&
        overloadTriedModels[0] == 'primary-model' &&
        overloadTriedModels[1] == 'backup-model',
    'Overloaded primary model falls back to backup model',
  );

  final quotaTriedModels = <String>[];
  var quotaRethrown = false;
  try {
    await runWithModelFallback<String>(
      models: const ['primary-model', 'backup-model'],
      wait: (_) async {},
      run: (model) async {
        quotaTriedModels.add(model);
        throw StateError('Quota exceeded [429]');
      },
    );
  } catch (_) {
    quotaRethrown = true;
  }
  check(
    quotaRethrown && quotaTriedModels.length == 1,
    'Quota errors do not retry or cycle fallback models',
  );

  final unavailableTriedModels = <String>[];
  final unavailableResult = await runWithModelFallback<String>(
    models: const ['retired-model', 'gemini-3.5-flash-lite'],
    wait: (_) async {},
    run: (model) async {
      unavailableTriedModels.add(model);
      if (model == 'retired-model') {
        throw StateError(
          'This model models/gemini-2.5-flash is no longer available to new users.',
        );
      }
      return 'ok:$model';
    },
  );
  check(
    unavailableResult == 'ok:gemini-3.5-flash-lite' &&
        unavailableTriedModels.length == 2 &&
        unavailableTriedModels[1] == 'gemini-3.5-flash-lite',
    'Retired or unavailable models fall back to the next model in the chain',
  );
}
