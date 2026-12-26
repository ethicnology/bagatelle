import 'dart:typed_data';

import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:test/test.dart';

void main() {
  test(
    'every baked Lisbon core, signature and label verifies normally',
    () async {
      final ops = LisbonDemoFixture.load();
      expect(ops, hasLength(7));
      expect(ops.first.groupId, LisbonDemoFixture.groupId);
      final charter = ops.first.payload as GroupCreated;
      for (final (index, member) in charter.members.indexed) {
        final toyScalar = Uint8List(32)..[31] = index + 1;
        expect(
          encodeLowerHex(const Secp256k1Adapter().deriveXOnlyPubkey(toyScalar)),
          member.authorXOnlyPubkeyHex,
        );
      }
      for (final (index, op) in ops.indexed) {
        expect(op.groupId, LisbonDemoFixture.groupId);
        final verified = LedgerOpCodec.decode(
          op.unsignedCoreBytes,
          declaredOpId: op.opId,
          signatureHex: op.signatureHex,
        );
        expect(verified.authorXOnlyPubkeyHex, op.authorXOnlyPubkeyHex);
        if (LisbonDemoFixture.expenseLabel(index) case final String label) {
          expect(
            await CommitmentManager.verify(
              op.commitments[CommitmentFieldId.label]!,
              FieldOpening(
                fieldId: CommitmentFieldId.label,
                salt32: Uint8List(32)..[31] = index,
                value: label,
              ),
            ),
            isTrue,
          );
        }
      }
      expect(GroupProjector.project(ops).orderedOps, hasLength(7));
    },
  );
}
