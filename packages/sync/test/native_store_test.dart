import 'dart:io';
import 'dart:typed_data';

import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:sync/sync.dart';
import 'package:test/test.dart';

void main() {
  test('SQLite UUID reset preserves the writer reservation', () async {
    final store = await SyncStore.openNativeMemory();
    final group = GroupId.hash([1]);
    try {
      expect(await store.observeLedger('one'), isTrue);
      await store.writeCursor(group, {'lastPeerSeq': 99});
      await store.writeWriter(
        group,
        {'seq': 11, 'time': 1234},
        expectedRevision: 0,
        reserve: true,
      );
      await expectLater(
        () => store.writeWriter(
          group,
          {'seq': 1},
          expectedRevision: 0,
          reserve: true,
        ),
        throwsStateError,
      );
      expect(await store.observeLedger('one'), isFalse);
      expect(await store.readCursor(group), {'lastPeerSeq': 99});
      expect(await store.observeLedger('restored'), isTrue);
      expect(await store.readCursor(group), isEmpty);
      expect(await store.readWriter(group), {
        'seq': 11,
        'time': 1234,
        'revision': 1,
      });
    } finally {
      await store.close();
    }
  });

  test('encrypted sync.sqlite reopens and rejects a wrong key', () async {
    final dir = await _scratch();
    final file = File('${dir.path}/sync.sqlite');
    final right = InMemorySecretsStore();
    final wrong = InMemorySecretsStore();
    final group = GroupId.hash([2]);
    try {
      await right.write('db.v1/sync', Uint8List(32)..[0] = 1);
      await wrong.write('db.v1/sync', Uint8List(32)..[0] = 2);
      final keys = BagatelleKeyManager(right);
      final store = await SyncStore.openNative(file.path, keys);
      try {
        await store.observeLedger('original');
        await store.writeWriter(
          group,
          {'seq': 2, 'time': 1234},
          expectedRevision: 0,
          reserve: true,
        );
      } finally {
        await store.close();
      }
      final header = await file
          .openRead(0, 16)
          .expand((bytes) => bytes)
          .toList();
      expect(header.length, 16);
      expect(String.fromCharCodes(header), isNot('SQLite format 3\u0000'));
      final reopened = await SyncStore.openNative(file.path, keys);
      try {
        expect(await reopened.readWriter(group), {
          'seq': 2,
          'time': 1234,
          'revision': 1,
        });
      } finally {
        await reopened.close();
      }
      await expectLater(
        () => SyncStore.openNative(file.path, BagatelleKeyManager(wrong)),
        throwsA(
          isA<SqliteException>().having(
            (error) => error.resultCode,
            'resultCode',
            SqlError.SQLITE_NOTADB,
          ),
        ),
      );
    } finally {
      right.close();
      wrong.close();
      await dir.delete(recursive: true);
    }
  });
}

Future<Directory> _scratch() async {
  final session = Platform.environment['OPENCODE_SESSION_ID'];
  if (session == null) {
    return Directory.systemTemp.createTemp('bagatelle_sync_');
  }
  final base = await Directory('/tmp/opencode/$session')
      .create(recursive: true);
  return base.createTemp('sync-db-test-');
}
