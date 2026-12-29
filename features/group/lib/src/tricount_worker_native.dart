import 'dart:async';
import 'dart:isolate';

import 'tricount_import.dart';

Future<TricountBatch> buildImportOnWorker(
  TricountCreationPlan plan,
  int minute,
  Uri base,
  List<Uri> relays,
  TricountImportCancellation cancellation,
) async {
  cancellation.check();
  final result = ReceivePort();
  Isolate? worker;
  var cancelled = false;
  unawaited(
    cancellation.stopped.then((_) {
      cancelled = true;
      worker?.kill(priority: Isolate.immediate);
    }),
  );
  try {
    worker = await Isolate.spawn(
      _build,
      (plan, minute, base, relays, result.sendPort),
      onExit: result.sendPort,
      onError: result.sendPort,
    );
    if (cancelled) worker.kill(priority: Isolate.immediate);
    final reply = await result.first;
    if (cancelled && reply is TricountBatch) reply.clear();
    cancellation.check();
    return switch (reply) {
      TricountBatch() => reply,
      TricountImportFailure() => throw TricountImportException(reply),
      _ => throw const TricountImportException(TricountImportFailure.failed),
    };
  } finally {
    worker = null;
    result.close();
  }
}

Future<void> _build(
  (TricountCreationPlan, int, Uri, List<Uri>, SendPort) input,
) async {
  final (plan, minute, base, relays, port) = input;
  try {
    Isolate.exit(port, await buildTricountBatch(plan, minute, base, relays));
  } on TricountImportException catch (error) {
    Isolate.exit(port, error.reason);
  } on Object {
    Isolate.exit(port, TricountImportFailure.failed);
  }
}
