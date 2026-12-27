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
    return await _requestSignature(input) ?? signAndClearKey(input);
  } finally {
    final key = input.secretKey32;
    key.fillRange(0, key.length, 0);
  }
}

_SigningWorker? _worker;
int _nextSigningId = 0;

Future<SignedLedgerOp?> _requestSignature(LedgerSigningInput input) async {
  _SigningWorker? worker;
  try {
    final active = worker = _worker ??= _SigningWorker();
    return await active.sign(input).timeout(const Duration(seconds: 5));
  } on Object {
    worker?.reset();
    return null;
  }
}

final class _SigningWorker {
  _SigningWorker() {
    void unavailable(JSObject _) => reset();
    _port
      ..onmessage = _receive.toJS
      ..onmessageerror = unavailable.toJS
      ..onerror = unavailable.toJS;
  }

  final _port = _Worker('crypto_worker.js');
  final _pending = <int, Completer<SignedLedgerOp?>>{};
  bool _closed = false;

  void _receive(SigningMessage message) {
    try {
      final data = message.data;
      if (data == null || !data.isA<JSObject>()) {
        throw const FormatException('Invalid signing worker reply');
      }
      final reply = data as SigningReply;
      final id = reply.id;
      final core = reply.core;
      final opId = reply.opId;
      final signature = reply.signature;
      if (id == null ||
          !id.isA<JSNumber>() ||
          core == null ||
          !core.isA<JSUint8Array>() ||
          opId == null ||
          !opId.isA<JSString>() ||
          signature == null ||
          !signature.isA<JSString>()) {
        throw const FormatException('Malformed signing worker fields');
      }
      final number = (id as JSNumber).toDartDouble;
      final correlation = number.toInt();
      final pending = _pending[correlation];
      if (number != correlation || pending == null) {
        throw const FormatException('Unexpected signing worker reply ID');
      }

      // This port belongs to the same-origin app asset. It replies only after
      // LedgerOpCodec.sign verified the signature. Still check the wire shape,
      // canonical core, and ID at this boundary.
      final signed = LedgerOpCodec.decodePreverifiedFromAuthenticatedStore(
        (core as JSUint8Array).toDart,
        declaredOpId: OpId.fromHex((opId as JSString).toDart),
        signatureHex: (signature as JSString).toDart,
      );
      _pending.remove(correlation);
      pending.complete(signed);
    } on Object {
      reset();
    }
  }

  void reset() {
    if (_closed) return;
    _closed = true;
    if (identical(_worker, this)) _worker = null;
    try {
      _port
        ..onmessage = null
        ..onmessageerror = null
        ..onerror = null
        ..terminate();
    } finally {
      for (final pending in _pending.values) {
        pending.complete();
      }
      _pending.clear();
    }
  }

  Future<SignedLedgerOp?> sign(LedgerSigningInput input) {
    final id = ++_nextSigningId;
    final pending = _pending[id] = Completer<SignedLedgerOp?>();
    // postMessage clones the typed array synchronously. Clear the local
    // transport buffer immediately, including the JS copy on Wasm.
    final transport = Uint8List.fromList(input.secretKey32);
    final jsKey = transport.toJS;
    try {
      _port.postMessage(
        SigningRequest(
          id: id,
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
    return pending.future;
  }
}
