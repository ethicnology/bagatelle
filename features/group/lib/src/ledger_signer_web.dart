import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';

import '../crypto_worker.dart';
import 'ledger_signer_shared.dart';

@JS('Worker')
extension type _Worker._(JSObject _) implements JSObject {
  external _Worker(String url);
  external set onmessage(JSFunction? handler);
  external set onmessageerror(JSFunction? handler);
  external set onerror(JSFunction? handler);
  external void postMessage(SigningRequest request);
  external void terminate();
}

Future<T> runLedgerWork<T>(T Function() work) async => work();

Future<SignedLedgerOp> signLedgerOp({
  GroupId? groupId,
  Iterable<OpId> causalParents = const [],
  required CoarseHlc hlc,
  required LedgerOpPayload payload,
  required Uint8List secretKey32,
}) async {
  final input = (
    groupId: groupId,
    causalParents: causalParents.toList(),
    hlc: hlc,
    payload: payload,
    secretKey32: Uint8List.fromList(secretKey32),
  );
  try {
    final reply = await _requestSignature(input);
    if (reply != null) {
      return LedgerOpCodec.decode(
        reply.core.toDart,
        declaredOpId: OpId.fromHex(reply.opId),
        signatureHex: reply.signature,
      );
    }
    return signAndClearKey(input);
  } finally {
    final key = input.secretKey32;
    key.fillRange(0, key.length, 0);
  }
}

Future<SigningReply?> _requestSignature(LedgerSigningInput input) async {
  _Worker? worker;
  try {
    final active = worker = _Worker('crypto_worker.js');
    final done = Completer<SigningReply?>();
    void unavailable(JSObject _) {
      if (!done.isCompleted) done.complete();
    }

    active.onmessage = ((SigningMessage message) {
      if (done.isCompleted) return;
      final data = message.data;
      done.complete(data == null ? null : data as SigningReply);
    }).toJS;
    active.onmessageerror = unavailable.toJS;
    active.onerror = unavailable.toJS;

    // postMessage clones the typed array synchronously. Clear the local
    // transport buffer immediately, including the JS copy on Wasm.
    final transport = Uint8List.fromList(input.secretKey32);
    final jsKey = transport.toJS;
    try {
      active.postMessage(
        SigningRequest(
          secretKey: jsKey,
          groupId: input.groupId?.toHex(),
          causalParents: [
            for (final parent in input.causalParents) parent.toHex().toJS,
          ].toJS,
          physicalUtcMinute: input.hlc.physicalUtcMinute,
          logical: input.hlc.logical,
          payload: LedgerOpCodec.encodePayloadForSigning(input.payload),
        ),
      );
    } finally {
      jsKey.toDart.fillRange(0, transport.length, 0);
      transport.fillRange(0, transport.length, 0);
    }
    return await done.future.timeout(const Duration(seconds: 5));
  } on Object {
    return null;
  } finally {
    if (worker != null) {
      worker
        ..onmessage = null
        ..onmessageerror = null
        ..onerror = null
        ..terminate();
    }
  }
}
