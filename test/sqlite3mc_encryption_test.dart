import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:primitives/primitives.dart';
import 'package:sqlite3/sqlite3.dart';

import '../tool/native_database.dart';

void main() {
  for (final (name, simulate) in <(String, Object? Function())>[
    ('missing', () => throw StateError('no such function: sqlite3mc_version')),
    ('no rows', () => null),
    ('empty', () => ''),
    ('unexpected vendor', () => 'SQLite'),
  ]) {
    test('$name cipher probe aborts before keying or schema access', () {
      final statements = <String>[];
      expect(
        () => configureSqlite3Mc(
          DatabaseKey32(Uint8List(32)),
          probeScalar: (sql) {
            statements.add(sql);
            return simulate();
          },
          queryScalar: (sql) {
            statements.add(sql);
            throw StateError('unexpected database access');
          },
        ),
        throwsStateError,
      );
      expect(statements, ['SELECT sqlite3mc_version();']);
    });
  }

  test('invalid database key lengths fail before creating a file', () {
    final dir = Directory.systemTemp.createTempSync('bagatelle-sqlite-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/must-not-exist.sqlite');
    for (final length in [0, 31, 33]) {
      expect(
        () => openNativeEncryptedDatabase(file.path, Uint8List(length)),
        throwsArgumentError,
      );
      expect(file.existsSync(), isFalse);
    }
  });

  test('native bootstrap encrypts the file and rejects a wrong key', () {
    final dir = Directory.systemTemp.createTempSync('bagatelle-sqlite-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = '${dir.path}/proof.sqlite';
    final key = Uint8List.fromList(List.filled(32, 0x31));
    final wrong = Uint8List.fromList(key)..[0] ^= 1;
    _proveEncryption(path, key, wrong);
  });
}

void _proveEncryption(String path, Uint8List key, Uint8List wrong) {
  final created = openNativeEncryptedDatabase(path, key);
  try {
    expect(
      created.select('SELECT sqlite3mc_version();').single.columnAt(0),
      startsWith('SQLite3 Multiple Ciphers'),
    );
    expect(
      created.select('PRAGMA journal_mode = WAL;').single.columnAt(0),
      'wal',
    );
    created.execute('CREATE TABLE proof (value TEXT NOT NULL)');
    created.execute("INSERT INTO proof VALUES ('encrypted')");
    expect(
      created.select('PRAGMA wal_checkpoint(TRUNCATE);').single['busy'],
      0,
    );
  } finally {
    created.close();
  }
  final file = File(path).openSync();
  try {
    final header = file.readSync(16);
    expect(header, hasLength(16));
    expect(header, isNot(orderedEquals('SQLite format 3\x00'.codeUnits)));
  } finally {
    file.closeSync();
  }
  final reopened = openNativeEncryptedDatabase(path, key);
  try {
    expect(
      reopened.select('SELECT value FROM proof').single['value'],
      'encrypted',
    );
  } finally {
    reopened.close();
  }
  expect(
    () => openNativeEncryptedDatabase(path, wrong).close(),
    throwsA(
      isA<SqliteException>().having(
        (error) => error.resultCode,
        'result code',
        SqlError.SQLITE_NOTADB,
      ),
    ),
  );
}
