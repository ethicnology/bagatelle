import 'dart:async';
import 'dart:isolate';

import 'package:ledger/ledger.dart';
import 'package:tricount/tricount.dart';

import 'tricount_import.dart';

Future<TricountBatch> buildImportOnWorker(
  TricountPreview preview,
  String memberId,
  int minute,
  Uri base,
  List<Uri> relays,
  TricountImportCancellation cancellation,
) async {
  cancellation.check();
  final result = ReceivePort();
  SendPort? control;
  var cancelled = false;
  unawaited(
    cancellation.stopped.then((_) {
      cancelled = true;
      control?.send(null);
    }),
  );
  try {
    await Isolate.spawn(
      _build,
      (preview, memberId, minute, base, relays, result.sendPort),
      onExit: result.sendPort,
      onError: result.sendPort,
    );
    final reply = await result.firstWhere((message) {
      if (message is! SendPort) return true;
      control = message;
      if (cancelled) control?.send(null);
      return false;
    });
    if (cancelled && reply is TricountBatch) reply.clear();
    cancellation.check();
    return switch (reply) {
      TricountBatch() => reply,
      TricountImportFailure() => throw TricountImportException(reply),
      _ => throw const TricountImportException(TricountImportFailure.failed),
    };
  } finally {
    control = null;
    result.close();
  }
}

Future<void> _build(
  (TricountPreview, String, int, Uri, List<Uri>, SendPort) input,
) async {
  final (preview, memberId, minute, base, relays, port) = input;
  final control = ReceivePort();
  final cancellation = TricountImportCancellation();
  control.listen((_) => cancellation.cancel());
  port.send(control.sendPort);
  final Object reply;
  try {
    final plan = TricountCreationPlan.fromPreview(preview, memberId);
    reply = await buildTricountBatch(
      plan,
      minute,
      base,
      relays,
      cancellation: cancellation,
      signOnWorker: _signOnWorker,
    );
  } on TricountImportException catch (error) {
    control.close();
    Isolate.exit(port, error.reason);
  } on Object {
    control.close();
    Isolate.exit(port, TricountImportFailure.failed);
  }
  control.close();
  Isolate.exit(port, reply);
}

// Each child gets its own copy of the signing key. The coordinator awaits
// both children before returning or honoring cancellation between pairs.
Future<SignedLedgerOp> _signOnWorker(TricountSigningInput input) =>
    Isolate.run(() {
      try {
        return signTricountExpense(input);
      } finally {
        input.secret.fillRange(0, input.secret.length, 0);
      }
    });
