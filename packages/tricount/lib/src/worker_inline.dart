import 'dart:async';

import 'failure.dart';

Future<T> runWorker<A, T>(
  FutureOr<T> Function(A) task,
  A input,
  Future<void> abort,
) {
  var cancelled = false;
  unawaited(abort.then((_) => cancelled = true));
  return Future(() {
    if (cancelled) throw const TricountException(TricountFailure.cancelled);
    return task(input);
  });
}
