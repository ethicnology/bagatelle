import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:group/group.dart';
import 'package:group/src/tricount_import.dart';
import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';
import 'package:sync/sync.dart';

import '../features/group/test/tricount_fixture.dart';
import '../tool/native_database.dart';

const _marker = 'workspace.v1/tricountImportInProgress';
final _relay = Uri.parse('wss://fixture.invalid');

void main() {
  test(
    'the first concurrent group listing cannot clean up an active import',
    () async {
      final fixture = await _Fixture.create();
      final opened = await fixture.open();
      final markerWritten = Completer<void>();
      final resume = Completer<void>();
      fixture.secrets.afterMarkerWrite = () {
        markerWritten.complete();
        return resume.future;
      };
      final importing = _import(opened.workspace);
      try {
        await markerWritten.future;
        expect(await opened.workspace.listGroups(), isEmpty);
        expect(fixture.secrets.values.containsKey(_marker), isTrue);
      } finally {
        resume.complete();
        try {
          await importing;
          expect(await opened.workspace.listGroups(), hasLength(1));
        } finally {
          await opened.close();
        }
      }
    },
  );

  for (final number in List.generate(7, (i) => i + 1)) {
    test('restart reconciles after secret write $number', () async {
      final fixture = await _Fixture.create();
      final opened = await fixture.open();
      final baseline = fixture.secrets.values.keys.toSet();
      fixture.secrets.failAfter = number;
      fixture.secrets.blockCleanup = true;
      await expectLater(
        _import(opened.workspace),
        throwsA(isA<TricountImportException>()),
      );
      expect(fixture.secrets.values.containsKey(_marker), isTrue);
      fixture.secrets.blockCleanup = false;
      await opened.close();
      final reopened = await fixture.open();
      try {
        expect(await reopened.workspace.listGroups(), isEmpty);
        expect(fixture.secrets.values.keys.toSet(), baseline);
      } finally {
        await reopened.close();
      }
    });
  }

  for (final (name, database, trigger) in [
    (
      'baseline',
      DatabaseSlot.sync,
      "BEFORE INSERT ON sync_meta WHEN NEW.key LIKE 'local-writes/%'",
    ),
    (
      'reservation',
      DatabaseSlot.sync,
      "BEFORE INSERT ON sync_meta WHEN NEW.key LIKE 'local-writes/%' AND EXISTS "
          '(SELECT 1 FROM sync_meta WHERE key = NEW.key)',
    ),
    (
      'after genesis',
      DatabaseSlot.ledger,
      'BEFORE INSERT ON ops WHEN (SELECT COUNT(*) FROM ops) = 1',
    ),
    ('openings', DatabaseSlot.ledger, 'BEFORE UPDATE OF openings_json ON ops'),
    ('local metadata', DatabaseSlot.ledger, 'BEFORE INSERT ON groups'),
  ]) {
    test('encrypted restart rolls back failure at $name', () async {
      final fixture = await _Fixture.create();
      final opened = await fixture.open();
      final baseline = fixture.secrets.values.keys.toSet();
      await fixture.sql(
        database,
        "CREATE TRIGGER fixture_failure $trigger "
        "BEGIN SELECT RAISE(ABORT, 'synthetic failure'); END;",
      );
      fixture.secrets.blockCleanup = true;
      await expectLater(
        _import(opened.workspace),
        throwsA(isA<TricountImportException>()),
      );
      final pending =
          jsonDecode(utf8.decode(fixture.secrets.values[_marker]!)) as Map;
      final group = GroupId.fromHex(pending['group'] as String);
      fixture.secrets.blockCleanup = false;
      await opened.close();
      final reopened = await fixture.open();
      try {
        expect(await reopened.workspace.listGroups(), isEmpty);
        expect(await reopened.ledger.readOps(group), isEmpty);
        expect(
          (await reopened.sync.readLocalShareProgress(
            reopened.ledger.instanceUuid,
            group,
          )).pending,
          isEmpty,
        );
        expect(fixture.secrets.values.keys.toSet(), baseline);
      } finally {
        await reopened.close();
      }
    });
  }

  for (final failedRead in [false, true]) {
    test(
      'lost commit reply never deletes committed keys (failedRead=$failedRead)',
      () async {
        final fixture = await _Fixture.create();
        final opened = await fixture.open(
          loseReply: true,
          failRead: failedRead,
        );
        if (failedRead) {
          await expectLater(
            _import(opened.workspace),
            throwsA(
              isA<TricountImportException>().having(
                (error) => error.reason,
                'reason',
                TricountImportFailure.unknown,
              ),
            ),
          );
          expect(fixture.secrets.values.containsKey(_marker), isTrue);
        } else {
          await _import(opened.workspace);
        }
        await opened.close();
        final reopened = await fixture.open();
        try {
          final group = (await reopened.workspace.listGroups()).single.groupId;
          expect(await reopened.ledger.readOps(group), hasLength(3));
          expect(await reopened.workspace.currentMember(group), MemberId('m0'));
          expect(await reopened.workspace.relays(group), [_relay]);
          expect(
            await reopened.workspace.shareState(group),
            GroupShareState.unsharedLocalWrites,
          );
          expect(
            await reopened.workspace.inviteLink(
              group,
              targetMemberId: MemberId('m1'),
            ),
            isA<Uri>(),
          );
          expect(fixture.secrets.values.containsKey(_marker), isFalse);
          expect(
            fixture.secrets.values.values.any(
              (value) => String.fromCharCodes(value).contains(fixtureToken),
            ),
            isFalse,
          );
        } finally {
          await reopened.close();
        }
      },
    );
  }

  test('cancellation before commit cannot leave a journal or marker', () async {
    final fixture = await _Fixture.create();
    final opened = await fixture.open();
    try {
      final source = await tricountFixture();
      final cancel = TricountImportCancellation();
      final outcome = opened.workspace.importTricount(
        source,
        '0',
        cancellation: cancel,
        onCommit: () => fail('cancelled work must not enter commit'),
      );
      cancel.cancel();
      await expectLater(
        outcome,
        throwsA(
          isA<TricountImportException>().having(
            (error) => error.reason,
            'reason',
            TricountImportFailure.cancelled,
          ),
        ),
      );
      expect(await opened.workspace.listGroups(), isEmpty);
      expect(fixture.secrets.values.containsKey(_marker), isFalse);
    } finally {
      await opened.close();
    }
  });

  test(
    'cancellation at the commit boundary cannot discard a committed group',
    () async {
      final fixture = await _Fixture.create();
      final opened = await fixture.open();
      try {
        final cancel = TricountImportCancellation();
        var enteredCommit = false;
        final result = await opened.workspace.importTricount(
          await tricountFixture(),
          '1',
          cancellation: cancel,
          onCommit: () {
            enteredCommit = true;
            cancel.cancel();
          },
        );
        expect(enteredCommit, isTrue);
        expect(
          (await opened.workspace.listGroups()).single.groupId,
          result.group,
        );
        expect(await opened.ledger.readOps(result.group), hasLength(3));
        expect(fixture.secrets.values.containsKey(_marker), isFalse);
      } finally {
        await opened.close();
      }
    },
  );
}

Future<Object> _import(GroupWorkspace workspace) async =>
    workspace.importTricount(
      await tricountFixture(),
      '1',
      cancellation: TricountImportCancellation(),
      onCommit: () {},
    );

final class _Fixture {
  _Fixture(this.root);
  final Directory root;
  final secrets = _FixtureSecrets();
  BagatelleKeyManager get keys => BagatelleKeyManager(secrets);
  static Future<_Fixture> create() async {
    final dir = await Directory.systemTemp.createTemp('tricount-recovery-');
    addTearDown(() => dir.delete(recursive: true));
    final fixture = _Fixture(dir);
    addTearDown(fixture.secrets.close);
    return fixture;
  }

  Future<void> sql(DatabaseSlot slot, String statement) async {
    final key = (await keys.getOrCreateDatabaseKey(slot)).copyBytes();
    final db = openNativeEncryptedDatabase(
      '${root.path}/${slot.name}.sqlite',
      key,
    );
    try {
      db.execute(statement);
    } finally {
      key.fillRange(0, key.length, 0);
      db.close();
    }
  }

  Future<_Opened> open({bool loseReply = false, bool failRead = false}) async {
    final key = (await keys.getOrCreateDatabaseKey(DatabaseSlot.ledger))
        .copyBytes();
    final ledger = LedgerRepository(
      await LedgerDatabase.openNative('${root.path}/ledger.sqlite', key),
    );
    key.fillRange(0, key.length, 0);
    final sync = await SyncStore.openNative('${root.path}/sync.sqlite', keys);
    final workspace = GroupWorkspace(
      ledger: loseReply ? _LostReply(ledger, failRead) : ledger,
      secrets: secrets,
      keys: keys,
      syncStore: sync,
      historicalQuote: (_, _) async => null,
      spotQuote: (_) async => null,
      inviteBase: Uri.parse('bagatelle://invite'),
      defaultRelays: [_relay],
      syncDebounce: const Duration(hours: 1),
    );
    return _Opened(workspace, ledger, sync);
  }
}

final class _Opened {
  _Opened(this.workspace, this.ledger, this.sync);
  final GroupWorkspace workspace;
  final LedgerRepository ledger;
  final SyncStore sync;
  Future<void> close() async {
    await workspace.dispose();
    await ledger.close();
    await sync.close();
  }
}

final class _FixtureSecrets extends SecretsStore {
  final values = <String, Uint8List>{};
  Future<void> Function()? afterMarkerWrite;
  int? failAfter;
  bool blockCleanup = false;
  @override
  bool get isPersistent => true;
  @override
  Future<Uint8List?> read(String key) async => values[key]?.sublist(0);
  @override
  Future<void> write(String key, Uint8List value) async {
    values[key] = value.sublist(0);
    if (key == _marker) await afterMarkerWrite?.call();
    if (failAfter case final n?) {
      failAfter = n - 1;
      if (n == 1) throw StateError('Synthetic interruption after write');
    }
  }

  @override
  Future<bool> writeIfAbsent(String key, Uint8List value) async {
    if (values.containsKey(key)) return false;
    await write(key, value);
    return true;
  }

  @override
  Future<void> delete(String key) async {
    if (blockCleanup) throw StateError('Synthetic interruption during cleanup');
    final value = values.remove(key);
    value?.fillRange(0, value.length, 0);
  }

  @override
  void close() {
    for (final value in values.values) {
      value.fillRange(0, value.length, 0);
    }
    values.clear();
  }
}

final class _LostReply implements GroupLedgerStore {
  _LostReply(this.inner, this.failRead);
  final LedgerRepository inner;
  final bool failRead;
  bool _pending = false;
  @override
  String get instanceUuid => inner.instanceUuid;
  @override
  Future<List<LocalLedgerGroup>> listGroups() => inner.listGroups();
  @override
  Future<List<StoredLedgerOp>> readOps(
    GroupId id, {
    int afterLocalSeq = 0,
    int? limit,
  }) => inner.readOps(id, afterLocalSeq: afterLocalSeq, limit: limit);
  @override
  Future<LocalLedgerGroup?> readLocalGroup(GroupId id) async {
    if (_pending) {
      _pending = false;
      throw StateError('Synthetic unavailable read');
    }
    return inner.readLocalGroup(id);
  }

  @override
  Future<void> mergeWithLocalGroup(
    Iterable<LedgerOpEntry> entries,
    GroupId group,
    LocalLedgerGroup Function(LocalLedgerGroup?) update,
  ) async {
    await inner.mergeWithLocalGroup(entries, group, update);
    _pending = failRead;
    throw StateError('Synthetic lost commit reply');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
