@TestOn('vm')
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import 'fixtures.dart';
import 'tricount_cases.dart' show edit, lucas;

void main() {
  test('concurrent identical reads share only an in-flight journal', () async {
    final connection = sqlite3.openInMemory();
    final ledger = LedgerRepository(
      await LedgerDatabase.open(NativeDatabase.opened(connection)),
    );
    addTearDown(ledger.close);
    final root = genesis();
    final bill = sign(root, expense(amount: BigInt.from(100)));
    await ledger.append(root);

    final (first, second, limited) = await (
      ledger.readOps(root.groupId),
      ledger.readOps(root.groupId),
      ledger.readOps(root.groupId, limit: 1),
    ).wait;
    expect(identical(first, second), isTrue);
    expect(identical(first, limited), isFalse);

    await ledger.append(bill);
    expect((await ledger.readOps(root.groupId)).map((row) => row.op.opId), [
      root.opId,
      bill.opId,
    ]);
    connection.execute(
      'UPDATE ops SET signature = zeroblob(64) WHERE op_id = ?',
      [bill.opId.toHex()],
    );
    await expectLater(ledger.readOps(root.groupId), throwsFormatException);
    await expectLater(ledger.readOps(root.groupId), throwsFormatException);
  });

  test(
    'a SQLite metadata failure after journal insertion rolls back both',
    () async {
      final scratch = await Directory.systemTemp.createTemp('ledger-atomic-');
      addTearDown(() => scratch.delete(recursive: true));
      final path = '${scratch.path}/ledger.sqlite';
      final root = genesis();
      final bill = sign(root, expense(amount: BigInt.from(100)));

      final connection = sqlite3.open(path);
      final destination = LedgerRepository(
        await LedgerDatabase.open(NativeDatabase.opened(connection)),
      );
      LocalLedgerGroup metadata(String title, String charter, String refs) =>
          LocalLedgerGroup(
            groupId: root.groupId,
            localTitle: title,
            charterJson: charter,
            localPrivateRefsJson: refs,
            createdAtUtcMinute: root.hlc.physicalUtcMinute,
          );
      final before = metadata('Local', '{"version":1}', '{"local":"ref"}');
      final incoming = metadata(
        'Incoming',
        '{"version":2}',
        '{"incoming":"ref"}',
      );
      try {
        await destination.merge([LedgerOpEntry(root)]);
        await destination.saveLocalGroup(before);
        connection.execute('''
        CREATE TRIGGER reject_metadata_after_insert
        BEFORE UPDATE ON groups
        WHEN EXISTS (SELECT 1 FROM ops WHERE op_id = '${bill.opId.toHex()}')
        BEGIN
          SELECT RAISE(ABORT, 'metadata write failed after journal insert');
        END
      ''');
        await expectLater(
          destination.mergeWithLocalGroup(
            [LedgerOpEntry(bill)],
            root.groupId,
            (_) => incoming,
          ),
          throwsA(
            isA<SqliteException>().having(
              (error) => error.toString(),
              'cause',
              contains('metadata write failed after journal insert'),
            ),
          ),
        );
      } finally {
        await destination.close();
      }

      final reopened = LedgerRepository(
        await LedgerDatabase.open(NativeDatabase.opened(sqlite3.open(path))),
      );
      try {
        expect(
          (await reopened.readOps(root.groupId)).map((row) => row.op.opId),
          [root.opId],
        );
        final local = (await reopened.readLocalGroup(root.groupId))!;
        expect(local.localTitle, before.localTitle);
        expect(local.charterJson, before.charterJson);
        expect(local.localPrivateRefsJson, before.localPrivateRefsJson);
        expect(local.createdAtUtcMinute, before.createdAtUtcMinute);
      } finally {
        await reopened.close();
      }
    },
  );

  test(
    'a rejected repayment append leaves the SQLite journal unchanged',
    () async {
      final repo = LedgerRepository(
        await LedgerDatabase.open(NativeDatabase.memory()),
      );
      addTearDown(repo.close);
      final root = genesis();
      final bill = sign(root, expense(amount: BigInt.from(100)));
      final merged = sign(
        root,
        settlement(1, amount: 50),
        author: 4,
        parents: [bill],
      );
      final draft = sign(root, settlement(2, amount: 100), parents: [bill]);
      await repo.merge([root, bill, merged].map(LedgerOpEntry.new));
      await expectLater(
        repo.append(
          draft,
          validate: (current) {
            final projection = GroupProjector.project(current);
            expect(balance(projection, alice, Pocket.sats), BigInt.from(50));
            throw StateError('The reviewed debt changed');
          },
        ),
        throwsStateError,
      );
      final posted = await repo.project(root.groupId);
      expect(posted.settlements.keys, [merged.opId]);
      expect(
        (await repo.readOps(root.groupId)).map((row) => row.op.opId),
        isNot(contains(draft.opId)),
      );
    },
  );

  test(
    'member alias openings are verified and kept across an open-slot claim',
    () async {
      final database = await LedgerDatabase.open(NativeDatabase.memory());
      final repo = LedgerRepository(database);
      addTearDown(repo.close);
      const field = CommitmentFieldId.memberAlias;
      final opening = FieldOpening(
        fieldId: field,
        salt32: fixtureScalar(42),
        value: 'Lucas',
      );
      final tampered = FieldOpening(
        fieldId: field,
        salt32: opening.salt32,
        value: 'Luc',
      );
      final root = genesis();
      final add = sign(
        root,
        MemberUpserted(
          member: LedgerMemberSpec(id: lucas),
          aliasCommitmentHex: await CommitmentManager.computeCommitmentHex(
            opening,
          ),
        ),
        author: 4,
      );
      final claim = sign(
        root,
        MemberUpserted(
          member: LedgerMemberSpec(id: lucas, authorXOnlyPubkeyHex: pubkey(5)),
        ),
        author: 5,
        parents: [add],
      );
      await repo.merge([
        LedgerOpEntry(add, openings: {field: tampered}),
        LedgerOpEntry(claim),
        LedgerOpEntry(root),
      ]);
      expect(
        (await repo.readOps(root.groupId)).expand((row) => row.openings.keys),
        isEmpty,
      );
      await repo.append(add, openings: {field: opening});
      final rows = await repo.readOps(root.groupId);
      final view = GroupProjector.project(rows.map((row) => row.op));
      final source = view.aliasSourceOpByMember[lucas];
      expect(source, add.opId);
      expect(
        rows.singleWhere((row) => row.op.opId == source).openings[field]?.value,
        'Lucas',
      );
    },
  );

  test(
    'only the alias author or its causally bound member can redact it',
    () async {
      final database = await LedgerDatabase.open(NativeDatabase.memory());
      final repo = LedgerRepository(database);
      addTearDown(repo.close);
      const field = CommitmentFieldId.memberAlias;
      final root = genesis();
      final opening = FieldOpening(
        fieldId: field,
        salt32: fixtureScalar(42),
        value: 'Lucas',
      );
      final target = sign(
        root,
        MemberUpserted(
          member: LedgerMemberSpec(id: lucas),
          aliasCommitmentHex: await CommitmentManager.computeCommitmentHex(
            opening,
          ),
        ),
        author: 4,
      );
      final claim = sign(
        root,
        MemberUpserted(
          member: LedgerMemberSpec(id: lucas, authorXOnlyPubkeyHex: pubkey(5)),
        ),
        author: 5,
        parents: [target],
      );
      final rotation = sign(
        root,
        MemberUpserted(
          member: LedgerMemberSpec(id: lucas, authorXOnlyPubkeyHex: pubkey(6)),
        ),
        author: 5,
        parents: [claim],
      );
      final payload = EvidenceRedacted(targetOpId: target.opId, fieldId: field);
      final outsider = sign(root, payload, parents: [rotation]);
      final unclaimed = sign(root, payload, author: 5, parents: [target]);
      final oldKey = sign(root, payload, author: 5, parents: [rotation]);
      final concurrent = sign(root, payload, author: 4);
      final wrongField = sign(
        root,
        EvidenceRedacted(
          targetOpId: target.opId,
          fieldId: CommitmentFieldId.label,
        ),
        author: 4,
        parents: [target],
      );
      final attemptedVoid = sign(
        root,
        OpVoided(targetOpId: target.opId),
        author: 4,
        parents: [rotation],
      );
      final original = LedgerOpEntry(target, openings: {field: opening});
      final rejected = [
        outsider,
        unclaimed,
        oldKey,
        concurrent,
        wrongField,
        attemptedVoid,
      ];
      await repo.merge([
        LedgerOpEntry(root),
        original,
        ...[claim, rotation, ...rejected].map(LedgerOpEntry.new),
      ]);
      final before = await repo.project(root.groupId);
      expect(before.appliedTips, {rotation.opId});
      expect(before.redactedFields, isEmpty);
      expect(before.voidedOpIds, isEmpty);
      final signer = sign(root, payload, author: 4, parents: [target]);
      final member = sign(root, payload, author: 6, parents: [rotation]);
      final bySigner = GroupProjector.project([root, target, signer]);
      expect(bySigner.redactedFields[target.opId], {field});
      await repo.append(member);
      await repo.merge([original, original]);
      final after = await repo.project(root.groupId);
      expect(after.appliedTips, {member.opId});
      expect(after.redactedFields[target.opId], {field});
      expect(after.voidedOpIds, isEmpty);
      expect(after.members[lucas]?.authorXOnlyPubkeyHex, pubkey(6));
      expect(after.aliasSourceOpByMember[lucas], target.opId);
      final row = (await repo.readOps(root.groupId))
          .singleWhere((row) => row.op.opId == target.opId);
      expect(row.openings, isEmpty);
      expect(row.redactedMask, 1 << (field.wireId - 1));
    },
  );

  test(
    'replacing, redacting and root voiding cannot resurrect revision openings',
    () async {
      final database = await LedgerDatabase.open(NativeDatabase.memory());
      final repo = LedgerRepository(database);
      addTearDown(repo.close);
      const field = CommitmentFieldId.label;
      final root = genesis();
      final original = FieldOpening(
        fieldId: field,
        salt32: fixtureScalar(42),
        value: 'Original',
      );
      final renamed = FieldOpening(
        fieldId: field,
        salt32: fixtureScalar(43),
        value: 'Revised',
      );
      final bill = sign(
        root,
        expense(
          amount: BigInt.one,
          labelCommitmentHex: await CommitmentManager.computeCommitmentHex(
            original,
          ),
        ),
      );
      final backup = LedgerOpEntry(bill, openings: {field: original});
      final revised = sign(
        root,
        edit(
          bill,
          labelCommitmentHex: await CommitmentManager.computeCommitmentHex(
            renamed,
          ),
        ),
        author: 4,
        parents: [bill],
      );
      final revisionBackup = LedgerOpEntry(revised, openings: {field: renamed});
      final branchVoid = sign(
        root,
        OpVoided(targetOpId: revised.opId),
        author: 4,
        parents: [revised],
      );
      final redact = sign(
        root,
        EvidenceRedacted(targetOpId: revised.opId, fieldId: field),
        author: 4,
        parents: [revised],
      );
      final rootVoid = sign(
        root,
        OpVoided(targetOpId: bill.opId),
        author: 4,
        parents: [revised],
      );
      final lateRevision = sign(
        root,
        edit(
          bill,
          replaces: revised,
          labelCommitmentHex: await CommitmentManager.computeCommitmentHex(
            renamed,
          ),
        ),
        author: 4,
        parents: [revised],
      );
      Future<GroupProjection> project() async => GroupProjector.project(
        (await repo.readOps(root.groupId)).map((row) => row.op),
      );
      Future<Map<CommitmentFieldId, FieldOpening>> openings(OpId id) async =>
          (await repo.readOps(root.groupId))
              .singleWhere((row) => row.op.opId == id)
              .openings;

      await repo.merge([LedgerOpEntry(root), backup]);
      expect(await openings(bill.opId), contains(field));
      await repo.merge([revisionBackup]);
      expect(await openings(bill.opId), isEmpty);
      expect(await openings(revised.opId), contains(field));
      await repo.merge([LedgerOpEntry(redact), revisionBackup]);
      expect(await openings(revised.opId), isEmpty);
      await repo.merge([LedgerOpEntry(branchVoid), backup, revisionBackup]);
      expect((await project()).expenses.single.effectiveOpId, bill.opId);
      expect(await openings(bill.opId), isEmpty);
      expect(await openings(revised.opId), isEmpty);
      await repo.merge([
        LedgerOpEntry(rootVoid),
        LedgerOpEntry(lateRevision, openings: {field: renamed}),
        backup,
        revisionBackup,
      ]);
      expect((await project()).expenses, isEmpty);
      expect(await openings(lateRevision.opId), isEmpty);
    },
  );

  test('reuse verified cores, but reject changed stored bytes', () async {
    final native = sqlite3.openInMemory();
    final database = await LedgerDatabase.open(NativeDatabase.opened(native));
    final repo = LedgerRepository(database);
    addTearDown(repo.close);
    final root = genesis();
    await repo.append(root);
    expect(
      identical((await repo.readOps(root.groupId)).single.op, root),
      isTrue,
    );
    expect(
      identical((await repo.readOps(root.groupId)).single.op, root),
      isTrue,
    );
    final cold = LedgerRepository(database);
    final decoded = (await cold.readOps(root.groupId)).single.op;
    expect(identical(decoded, root), isFalse);
    expect(
      identical((await cold.readOps(root.groupId)).single.op, decoded),
      isTrue,
    );

    native.execute('UPDATE ops SET signature = ? WHERE op_id = ?', [
      Uint8List(64),
      root.opId.toHex(),
    ]);
    await expectLater(repo.readOps(root.groupId), throwsFormatException);

    final corruptCore = root.unsignedCoreBytes.toList()..[0] = 0;
    native.execute(
      'UPDATE ops SET signature = ?, unsigned_core = ? WHERE op_id = ?',
      [
        decodeLowerHex(root.signatureHex, length: 64),
        Uint8List.fromList(corruptCore),
        root.opId.toHex(),
      ],
    );
    await expectLater(repo.readOps(root.groupId), throwsFormatException);
  });

  test(
    'local groups are listed in creation order with charter metadata',
    () async {
      final database = await LedgerDatabase.open(NativeDatabase.memory());
      addTearDown(database.close);
      final repo = LedgerRepository(database);
      expect(await repo.listGroups(), isEmpty);
      for (final minute in [5, 2]) {
        await repo.saveLocalGroup(
          LocalLedgerGroup(
            groupId: GroupId.hash(fixtureScalar(minute)),
            localTitle: 'Group $minute',
            charterJson: '{"members":[]}',
            localPrivateRefsJson: '{}',
            createdAtUtcMinute: minute,
          ),
        );
      }
      final groups = await repo.listGroups();
      expect(groups.map((group) => group.localTitle), ['Group 2', 'Group 5']);
      expect(groups.first.charterJson, '{"members":[]}');
    },
  );

  test('HMAC framing agrees with an independent vector and rejects invalid openings', () async {
    final opening = FieldOpening(
      fieldId: CommitmentFieldId.label,
      salt32: fixtureScalar(42),
      value: 'Café',
    );
    final label = await CommitmentManager.computeCommitmentHex(opening);
    expect(
      label,
      '6b2b84b475700cc62a8ebaaff60685b93b988319f827ab3518465ce339df61cb',
    );
    expect(await CommitmentManager.verify(label, opening), isTrue);
    final root = genesis();
    final op = sign(
      root,
      expense(amount: BigInt.one, labelCommitmentHex: label),
    );
    final tampered = FieldOpening(
      fieldId: CommitmentFieldId.label,
      salt32: opening.salt32,
      value: 'Changed',
    );
    final unrelated = FieldOpening.fresh(
      fieldId: CommitmentFieldId.onChainRef,
      value: 'detachable transaction',
    );
    expect(
      await CommitmentManager.verifyAndFilterOpenings(op, {
        CommitmentFieldId.label: tampered,
        CommitmentFieldId.onChainRef: unrelated,
        CommitmentFieldId.externalRef: opening,
      }),
      isEmpty,
    );
    expect(
      await CommitmentManager.verifyAndFilterOpenings(op, {
        CommitmentFieldId.label: opening,
      }),
      {CommitmentFieldId.label: opening},
    );
    expect(GroupProjector.project([root, op]).orderedOps.last.opId, op.opId);
  });

  test('late targets cannot resurrect redacted fields, core or sequence are never rebuilt', () async {
    final native = sqlite3.openInMemory();
    final database = await LedgerDatabase.open(NativeDatabase.opened(native));
    var closed = false;
    addTearDown(() async {
      if (!closed) await database.close();
    });
    final repository = LedgerRepository(database);
    final root = genesis();
    final label = FieldOpening.fresh(
      fieldId: CommitmentFieldId.label,
      value: 'Local test label',
    );
    final onChain = FieldOpening.fresh(
      fieldId: CommitmentFieldId.onChainRef,
      value: '${'aa' * 32}:1',
    );
    final tab = sign(
      root,
      expense(
        amount: BigInt.parse('9007199254740993'),
        labelCommitmentHex: await CommitmentManager.computeCommitmentHex(label),
        evidence: CommittedRefEvidence(
          fieldId: CommitmentFieldId.onChainRef,
          network: BitcoinNetwork.mainnet,
          vout: 1,
          commitmentHex: await CommitmentManager.computeCommitmentHex(onChain),
        ),
      ),
    );
    final redact = sign(
      root,
      EvidenceRedacted(targetOpId: tab.opId, fieldId: CommitmentFieldId.label),
      parents: [tab],
    );
    final forged = sign(
      root,
      EvidenceRedacted(
        targetOpId: tab.opId,
        fieldId: CommitmentFieldId.onChainRef,
      ),
      parents: [tab],
      author: 4,
    );
    final voidTab = sign(
      root,
      OpVoided(targetOpId: tab.opId),
      parents: [redact],
    );
    final backup = LedgerOpEntry(
      tab,
      openings: {
        CommitmentFieldId.label: label,
        CommitmentFieldId.onChainRef: onChain,
      },
    );

    await repository.merge([
      LedgerOpEntry(root),
      LedgerOpEntry(redact),
      LedgerOpEntry(forged),
    ]);
    expect(
      (await repository.project(root.groupId)).pendingMissingParentOpIds,
      containsAll([redact.opId, forged.opId]),
    );
    await repository.merge([backup]);
    var saved = native.select('SELECT * FROM ops WHERE op_id = ?', [
      tab.opId.toHex(),
    ]).single;
    final sequence = saved['local_seq'];
    expect(saved['redacted_mask'], 1);
    expect(saved['openings_json'], isNot(contains('Local test label')));
    expect(saved['openings_json'], contains(onChain.value));
    expect(saved['unsigned_core'], tab.unsignedCoreBytes);
    expect(saved['signature'], decodeLowerHex(tab.signatureHex, length: 64));

    await repository.merge([backup, LedgerOpEntry(voidTab)]);
    await repository.merge([backup, LedgerOpEntry(redact), backup]);
    saved = native.select('SELECT * FROM ops WHERE op_id = ?', [
      tab.opId.toHex(),
    ]).single;
    expect(saved['local_seq'], sequence);
    expect(saved['redacted_mask'], 3);
    expect(saved['openings_json'], isNull);
    expect(saved['unsigned_core'], tab.unsignedCoreBytes);
    expect(saved['signature'], decodeLowerHex(tab.signatureHex, length: 64));
    final export = await repository.readOps(root.groupId);
    expect(
      export.where((row) => row.op.opId == tab.opId).single.openings,
      isEmpty,
    );
    expect(export, hasLength(5));
    expect(
      (await repository.project(root.groupId)).voidedOpIds,
      contains(tab.opId),
    );
    await database.close();
    closed = true;

    final restoredDb = await LedgerDatabase.open(NativeDatabase.memory());
    addTearDown(restoredDb.close);
    final restored = LedgerRepository(restoredDb);
    await restored.merge([backup, ...export.reversed.map((row) => row.entry)]);
    await restored.merge([backup]);
    final restoredTab = (await restored.readOps(root.groupId))
        .singleWhere((row) => row.op.opId == tab.opId);
    expect(restoredTab.openings, isEmpty);
    expect(restoredTab.redactedMask, 3);
  });

  test(
    'invalid openings never invalidate a core or replace its valid opening',
    () async {
      final db = await LedgerDatabase.open(NativeDatabase.memory());
      addTearDown(db.close);
      final repository = LedgerRepository(db);
      final root = genesis();
      final valid = FieldOpening.fresh(
        fieldId: CommitmentFieldId.label,
        value: 'Valid',
      );
      final invalid = FieldOpening(
        fieldId: CommitmentFieldId.label,
        salt32: valid.salt32,
        value: 'Invalid',
      );
      final label = await CommitmentManager.computeCommitmentHex(valid);
      final tab = sign(
        root,
        expense(amount: BigInt.one, labelCommitmentHex: label),
      );
      await repository.append(
        tab,
        openings: {CommitmentFieldId.label: invalid},
      );
      await repository.append(root);
      expect((await repository.readOps(root.groupId)).first.openings, isEmpty);
      await repository.append(tab, openings: {CommitmentFieldId.label: valid});
      await repository.append(
        tab,
        openings: {CommitmentFieldId.label: invalid},
      );
      expect(
        (await repository.readOps(root.groupId))
            .first
            .openings
            .values
            .single
            .value,
        'Valid',
      );
    },
  );

  test('encrypted ledger.sqlite reopens with stable metadata and fails closed on a wrong key', () async {
    final dir = await Directory.systemTemp.createTemp('ledger-wave1a-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/ledger.sqlite');
    final key = fixtureScalar(91);
    await expectLater(
      LedgerDatabase.openNative(file.path, key.sublist(0, 31)),
      throwsArgumentError,
    );
    expect(await file.exists(), isFalse);
    final root = genesis();
    final db = await LedgerDatabase.openNative(file.path, key);
    final instance = db.ledgerInstanceUuid;
    try {
      final repository = LedgerRepository(db);
      await repository.saveLocalGroup(
        LocalLedgerGroup(
          groupId: root.groupId,
          localTitle: 'Local test title',
          charterJson: '{"m0":"Local test name"}',
          localPrivateRefsJson: '{}',
          createdAtUtcMinute: 100,
        ),
      );
      await repository.append(root);
    } finally {
      await db.close();
    }
    final raw = await file.readAsBytes();
    expect(raw.take(16), isNot(orderedEquals('SQLite format 3\x00'.codeUnits)));
    expect(String.fromCharCodes(raw), isNot(contains('Local test title')));
    await expectLater(
      LedgerDatabase.openNative(file.path, fixtureScalar(92)),
      throwsA(
        isA<SqliteException>().having(
          (error) => error.resultCode,
          'result code',
          SqlError.SQLITE_NOTADB,
        ),
      ),
    );
    final reopened = await LedgerDatabase.openNative(file.path, key);
    try {
      final repository = LedgerRepository(reopened);
      expect(reopened.ledgerInstanceUuid, instance);
      final local = await repository.readLocalGroup(root.groupId);
      expect(local?.localTitle, 'Local test title');
      expect(local?.charterJson, '{"m0":"Local test name"}');
      expect(
        (await repository.readOps(root.groupId)).single.op.opId,
        root.opId,
      );
    } finally {
      await reopened.close();
    }
  });
}
