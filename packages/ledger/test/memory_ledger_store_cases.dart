import 'dart:convert';

import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';

import 'fixtures.dart';

void memoryLedgerStoreCases(
  void Function(String, Future<void> Function()) check,
) {
  check(
    'trusted restore preserves projection and validates the canonical core',
    () async {
      final root = genesis();
      final bill = sign(root, expense(amount: BigInt.from(123)));
      final store = MemoryLedgerStore();
      await store.saveLocalGroup(
        LocalLedgerGroup(
          groupId: root.groupId,
          localTitle: 'Test group',
          charterJson: '{}',
          localPrivateRefsJson: '{}',
          createdAtUtcMinute: 100,
        ),
      );
      await store.merge([LedgerOpEntry(bill), LedgerOpEntry(root)]);
      final snapshot = store.snapshot();
      final restored = MemoryLedgerStore.restore(
        snapshot,
        trustedPreverified: true,
      );
      same(restored.snapshot(), snapshot);
      final view = await restored.project(root.groupId);
      final original = await store.project(root.groupId);
      same(view.appliedTips.single, original.appliedTips.single);
      same(view.expenses.single.op.opId, original.expenses.single.op.opId);
      same(balance(view, alice, Pocket.sats), BigInt.from(123));
      same(balance(view, bob, Pocket.sats), BigInt.from(-123));
      await restored.close();
      await store.close();

      String mutate(void Function(List<Object?>) edit) {
        final envelope = jsonDecode(snapshot) as List<Object?>;
        final journal = envelope[3]! as List<Object?>;
        edit(journal.first! as List<Object?>);
        return jsonEncode(envelope);
      }

      final idMismatch = mutate((row) => row[0] = root.opId.toHex());
      invalid(
        () => MemoryLedgerStore.restore(idMismatch, trustedPreverified: true),
      );
      final noncanonical = mutate((row) {
        final core = utf8.encode(' ${utf8.decode(bill.unsignedCoreBytes)}');
        row[0] = OpId.hash(core).toHex();
        row[1] = base64Encode(core);
      });
      invalid(
        () => MemoryLedgerStore.restore(noncanonical, trustedPreverified: true),
      );
      final malformedSignature = mutate((row) => row[2] = 'not hex');
      invalid(
        () => MemoryLedgerStore.restore(
          malformedSignature,
          trustedPreverified: true,
        ),
      );

      // Only the signature check differs; explicitly supply synthetic bytes to
      // distinguish the fast path from the untrusted default in this test.
      final unverifiedSignature = mutate((row) => row[2] = root.signatureHex);
      invalid(() => MemoryLedgerStore.restore(unverifiedSignature));
      final preverified = MemoryLedgerStore.restore(
        unverifiedSignature,
        trustedPreverified: true,
      );
      same(
        (await preverified.project(root.groupId)).appliedTips.single,
        bill.opId,
      );
      await preverified.close();
    },
  );
}
