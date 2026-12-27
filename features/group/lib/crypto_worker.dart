import 'dart:js_interop';

import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';

import 'src/ledger_signer_shared.dart';

extension type SigningRequest._(JSObject _) implements JSObject {
  external SigningRequest({
    required int id,
    required JSUint8Array secretKey,
    required String? groupId,
    required JSArray<JSString> causalParents,
    required int physicalUtcMinute,
    required int logical,
    required String payload,
  });

  external int get id;
  external JSUint8Array get secretKey;
  external String? get groupId;
  external JSArray<JSString> get causalParents;
  external int get physicalUtcMinute;
  external int get logical;
  external String get payload;
}

extension type SigningReply._(JSObject _) implements JSObject {
  external SigningReply({
    required int id,
    required JSUint8Array core,
    required String opId,
    required String signature,
  });

  external JSAny? get id;
  external JSAny? get core;
  external JSAny? get opId;
  external JSAny? get signature;
}

extension type SigningMessage._(JSObject _) implements JSObject {
  external JSAny? get data;
}

@JS('onmessage')
external set _onMessage(JSFunction listener);

@JS('postMessage')
external void _postMessage(JSAny? message);

void startCryptoWorker() {
  _onMessage = ((SigningMessage message) {
    try {
      final request = message.data as SigningRequest;
      final key = request.secretKey.toDart;
      final SignedLedgerOp op;
      try {
        final hlc = CoarseHlc(request.physicalUtcMinute, request.logical);
        op = signAndClearKey((
          secretKey32: key,
          groupId: switch (request.groupId) {
            final id? => GroupId.fromHex(id),
            null => null,
          },
          causalParents: [
            for (final parent in request.causalParents.toDart)
              OpId.fromHex(parent.toDart),
          ],
          hlc: hlc,
          payload: LedgerOpCodec.decodePayloadForSigning(
            request.payload,
            hlc: hlc,
          ),
        ));
      } finally {
        key.fillRange(0, key.length, 0);
      }
      _postMessage(
        SigningReply(
          id: request.id,
          core: op.unsignedCoreBytes.toJS,
          opId: op.opId.toHex(),
          signature: op.signatureHex,
        ),
      );
    } on Object {
      // Do not transport Dart errors or input values across the boundary.
      _postMessage(null);
    }
  }).toJS;
}
