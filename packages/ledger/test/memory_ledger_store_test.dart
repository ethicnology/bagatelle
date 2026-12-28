import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:test/test.dart';

import 'fixtures.dart';
import 'memory_ledger_store_cases.dart';

void main() {
  memoryLedgerStoreCases(test);
  test(
    'a reopened snapshot retains groups, journal order, and redaction',
    () async {
      String? snapshot;
      final store = MemoryLedgerStore(persist: (next) async => snapshot = next);
      final root = genesis();
      final group = root.groupId;
      await store.saveLocalGroup(
        LocalLedgerGroup(
          groupId: group,
          localTitle: 'Local only',
          charterJson: '{}',
          localPrivateRefsJson: '{}',
          createdAtUtcMinute: 12,
        ),
      );
      final opening = FieldOpening.fresh(
        fieldId: CommitmentFieldId.label,
        value: 'Old label',
      );
      final added = sign(
        root,
        expense(
          amount: BigInt.one,
          labelCommitmentHex: await CommitmentManager.computeCommitmentHex(
            opening,
          ),
        ),
      );
      final voided = sign(
        root,
        OpVoided(targetOpId: added.opId),
        minute: 102,
        parents: [added],
      );
      final entry = LedgerOpEntry(added, openings: {opening.fieldId: opening});
      await store.merge([LedgerOpEntry(root), LedgerOpEntry(voided), entry]);
      expect(snapshot, isNot(contains(opening.value)));
      final reopened = MemoryLedgerStore.restore(snapshot!);
      expect(reopened.instanceUuid, store.instanceUuid);
      expect((await reopened.listGroups()).single.localTitle, 'Local only');
      await reopened.merge([entry]);
      final journal = await reopened.readOps(group);
      expect(journal.map((row) => row.localSeq), [1, 2, 3]);
      expect(journal.last.openings, isEmpty);
      expect((await reopened.project(group)).voidedOpIds, contains(added.opId));
      await store.close();
      await reopened.close();
    },
  );

  test('failed snapshot writes do not change the visible state', () async {
    final root = genesis();
    final store = MemoryLedgerStore(
      persist: (_) async => throw StateError('quota'),
    );
    await expectLater(store.append(root), throwsStateError);
    expect(await store.readOps(root.groupId), isEmpty);
    await store.close();
  });

  test('reopening the durable snapshot blocks stale reads and writes until resolved', () async {
    String? durable;
    var failWrite = false;
    var failRead = false;
    final store = MemoryLedgerStore(
      persist: (snapshot) async {
        if (failWrite) throw StateError('Transaction aborted');
        durable = snapshot;
      },
      readPersisted: () async {
        if (failRead) throw StateError('Snapshot unavailable');
        return durable;
      },
    );
    addTearDown(store.close);
    final root = genesis();
    final bill = sign(root, expense(amount: BigInt.from(100)));
    await store.append(root);
    failWrite = true;
    await expectLater(store.append(bill), throwsStateError);
    failWrite = false;
    failRead = true;
    await expectLater(store.readOps(root.groupId), throwsStateError);
    await expectLater(store.append(bill), throwsStateError);
    failRead = false;
    expect((await store.readOps(root.groupId)).map((row) => row.op.opId), [
      root.opId,
    ]);
    await store.append(bill);
    expect((await store.readOps(root.groupId)).map((row) => row.op.opId), [
      root.opId,
      bill.opId,
    ]);
  });
}
