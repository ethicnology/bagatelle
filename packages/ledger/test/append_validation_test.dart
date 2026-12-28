@TestOn('vm')
library;

import 'dart:async';

import 'package:drift/native.dart';
import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:test/test.dart';

import 'fixtures.dart' hide same;

Future<GroupLedgerStore> _sqlite() async =>
    LedgerRepository(await LedgerDatabase.open(NativeDatabase.memory()));

void main() {
  for (final (name, open) in [
    ('memory', () async => MemoryLedgerStore()),
    ('SQLite', _sqlite),
  ]) {
    test('$name validates known cores and new openings atomically', () async {
      final store = await open();
      addTearDown(store.close);
      final root = genesis();
      const field = CommitmentFieldId.label;
      final opening = FieldOpening(
        fieldId: field,
        salt32: fixtureScalar(42),
        value: 'Test label',
      );
      final bill = sign(
        root,
        expense(
          amount: BigInt.from(100),
          labelCommitmentHex: await CommitmentManager.computeCommitmentHex(
            opening,
          ),
        ),
      );
      await store.merge([root, bill].map(LedgerOpEntry.new));
      final openings = {field: opening};
      final blocked = StateError('Rejected by the caller');
      await expectLater(
        store.append(
          bill,
          openings: openings,
          validate: (current) {
            expect(current.map((op) => op.opId), [root.opId, bill.opId]);
            throw blocked;
          },
        ),
        throwsA(same(blocked)),
      );
      expect((await store.readOps(root.groupId)).last.openings, isEmpty);
      await expectLater(
        store.append(
          bill,
          openings: openings,
          validate: (_) => LedgerAppendDecision.reject,
        ),
        throwsStateError,
      );
      expect((await store.readOps(root.groupId)).last.openings, isEmpty);
      await store.append(
        bill,
        openings: openings,
        validate: (current) {
          expect(current.map((op) => op.opId), [root.opId, bill.opId]);
          return LedgerAppendDecision.allow;
        },
      );
      final rows = await store.readOps(root.groupId);
      expect(rows, hasLength(2));
      expect(rows.last.openings[field]?.value, opening.value);
      final following = sign(root, settlement(1), parents: [bill]);
      await store.append(
        following,
        validate: (_) => LedgerAppendDecision.allow,
      );
      expect((await store.readOps(root.groupId)).last.op.opId, following.opId);
    });
  }

  test(
    'overlapping SQLite writers validate against the committed winner',
    () async {
      final store = await _sqlite();
      addTearDown(store.close);
      final root = genesis();
      await store.append(root);
      final first = sign(root, settlement(1), author: 4);
      final second = sign(root, settlement(2));
      final entered = Completer<void>();
      var firstReturned = false;
      final firstWrite = store
          .append(
            first,
            validate: (_) {
              entered.complete();
              return LedgerAppendDecision.allow;
            },
          )
          .then((_) => firstReturned = true);
      await entered.future;
      expect(firstReturned, isFalse);
      final secondWrite = store.append(
        second,
        validate: (current) {
          expect(current.map((op) => op.opId), contains(first.opId));
          return LedgerAppendDecision.reject;
        },
      );
      await Future.wait([
        firstWrite,
        expectLater(secondWrite, throwsStateError),
      ]);
      expect((await store.readOps(root.groupId)).map((row) => row.op.opId), [
        root.opId,
        first.opId,
      ]);
    },
  );
}
