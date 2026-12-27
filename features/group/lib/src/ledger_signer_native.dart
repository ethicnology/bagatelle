import 'dart:isolate';
import 'dart:typed_data';

import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';

import 'ledger_signer_shared.dart';

Future<T> runLedgerWork<T>(T Function() work) => Isolate.run(work);

Future<SignedLedgerOp> signLedgerOp({
  GroupId? groupId,
  Iterable<OpId> causalParents = const [],
  required CoarseHlc hlc,
  required LedgerOpPayload payload,
  required Uint8List secretKey32,
}) async {
  final key = Uint8List.fromList(secretKey32);
  try {
    return await _signInIsolate((
      groupId: groupId,
      causalParents: causalParents.toList(),
      hlc: hlc,
      payload: payload,
      secretKey32: key,
    ));
  } finally {
    key.fillRange(0, key.length, 0);
  }
}

Future<SignedLedgerOp> _signInIsolate(LedgerSigningInput input) =>
    Isolate.run(() => signAndClearKey(input));
