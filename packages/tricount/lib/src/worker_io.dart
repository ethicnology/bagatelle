import 'dart:async';
import 'dart:isolate';

import 'failure.dart';

Future<T> runWorker<A, T>(
  FutureOr<T> Function(A) task,
  A input,
  Future<void> abort,
) async {
  final port = ReceivePort();
  Isolate? isolate;
  var aborted = false;
  unawaited(
    abort.then((_) {
      aborted = true;
      isolate?.kill(priority: Isolate.immediate);
    }),
  );
  try {
    isolate = await Isolate.spawn(
      _work<A, T>,
      (task, input, port.sendPort),
      onExit: port.sendPort,
      onError: port.sendPort,
    );
    if (aborted) isolate.kill(priority: Isolate.immediate);
    final result = await port.first;
    if (aborted) throw const TricountException(TricountFailure.cancelled);
    if (result case (final T value, null)) return value;
    if (result case (null, final TricountFailure failure)) {
      throw TricountException(failure);
    }
    throw const TricountException(TricountFailure.unreadableFormat);
  } finally {
    port.close();
    isolate = null;
  }
}

Future<void> _work<A, T>((FutureOr<T> Function(A), A, SendPort) request) async {
  final (task, input, port) = request;
  final (T?, TricountFailure?) result;
  try {
    result = (await task(input), null);
  } on TricountException catch (error) {
    Isolate.exit(port, (null, error.failure));
  } on Object {
    Isolate.exit(port, (null, TricountFailure.unreadableFormat));
  }
  Isolate.exit(port, result);
}
