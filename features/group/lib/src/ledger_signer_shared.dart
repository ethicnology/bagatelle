import 'dart:typed_data';

import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';

typedef LedgerSigningInput = ({
  GroupId? groupId,
  List<OpId> causalParents,
  CoarseHlc hlc,
  LedgerOpPayload payload,
  Uint8List secretKey32,
});

/// Takes ownership of the temporary signing key, also on failure.
SignedLedgerOp signAndClearKey(LedgerSigningInput input) {
  final key = input.secretKey32;
  try {
    return LedgerOpCodec.sign(
      groupId: input.groupId,
      causalParents: input.causalParents,
      hlc: input.hlc,
      payload: input.payload,
      secretKey32: key,
    );
  } finally {
    key.fillRange(0, key.length, 0);
  }
}
