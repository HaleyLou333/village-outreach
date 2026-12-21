import 'dart:async';

/// Shares only an operation that is currently in flight.
/// A later invocation after completion (success or failure) starts fresh.
/// Scope instances to one screen/task and, for private data, one account.
class SingleFlight<T> {
  Future<T>? _pending;

  Future<T> run(Future<T> Function() operation) {
    final pending = _pending;
    if (pending != null) return pending;

    final completer = Completer<T>();
    _pending = completer.future;

    // Install the shared future before invoking the operation, including
    // synchronous callbacks from UI actions within the same frame.
    unawaited(
      Future<T>.sync(operation).then<void>(
        (value) {
          _pending = null;
          completer.complete(value);
        },
        onError: (Object error, StackTrace stackTrace) {
          _pending = null;
          completer.completeError(error, stackTrace);
        },
      ),
    );
    return completer.future;
  }
}
