// Standalone checks for cooperative cancellation of question-generation jobs.

import 'dart:async';
import 'dart:io';

import 'package:askagain/services/generation_cancellation.dart';

Future<void> main() async {
  void check(bool passed, String label) {
    if (!passed) throw StateError(label);
    stdout.writeln('PASS $label');
  }

  // --- Active Wait Cancellation ---
  final token = GenerationCancellation();
  final pendingWork = token.untilCancelled(Completer<String>().future);
  token.cancel();
  token.cancel();

  var activeWaitStopped = false;
  try {
    await pendingWork.timeout(const Duration(seconds: 1));
  } on GenerationCancelled {
    activeWaitStopped = true;
  }
  check(
    activeWaitStopped && token.isCancelled,
    'Cancel releases an active wait',
  );

  // --- Subsequent Batch Guard ---
  var nextBatchStopped = false;
  try {
    token.throwIfCancelled();
  } on GenerationCancelled {
    nextBatchStopped = true;
  }
  check(nextBatchStopped, 'Cancelled jobs cannot start another batch');

  // --- Uncancelled Completion ---
  final activeToken = GenerationCancellation();
  check(
    await activeToken.untilCancelled(Future.value(3)) == 3,
    'Normal work completes without cancellation',
  );
}
