import 'dart:async';

/// Sentinel exception thrown when an in-flight generation job is cancelled.
class GenerationCancelled implements Exception {
  const GenerationCancelled();
}

/// Cooperative cancellation token for AI generation workflows.
///
/// Stops waiting for an active model call and prevents subsequent batches.
/// The provider may still finish a request that was already sent.
class GenerationCancellation {
  final _signal = Completer<void>();

  /// Whether [cancel] has been called.
  bool get isCancelled => _signal.isCompleted;

  /// Signals cancellation to any awaiting callers. Safe to call repeatedly.
  void cancel() {
    if (!_signal.isCompleted) {
      _signal.complete();
    }
  }

  /// Throws [GenerationCancelled] immediately if this token is cancelled.
  void throwIfCancelled() {
    if (isCancelled) {
      throw const GenerationCancelled();
    }
  }

  /// Races [operation] against cancellation, rejecting with
  /// [GenerationCancelled] as soon as [cancel] is triggered.
  Future<T> untilCancelled<T>(Future<T> operation) {
    throwIfCancelled();
    return Future.any<T>([
      operation,
      _signal.future.then<T>((_) => throw const GenerationCancelled()),
    ]);
  }
}
