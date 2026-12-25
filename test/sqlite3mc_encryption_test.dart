import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import '../tool/native_database.dart';

void main() {
  test('native bootstrap requires a nonempty cipher_version', () {
    final db = sqlite3.openInMemory();
    addTearDown(db.close);
    final pragma = db.select('PRAGMA cipher_version');
    Object? vendorVersion;
    try {
      vendorVersion = db
          .select('SELECT sqlite3mc_version()')
          .single
          .columnAt(0);
    } on SqliteException {
      vendorVersion = 'unavailable';
    }
    // Report diagnostic evidence even when the required pragma fails.
    stdout.writeln(
      'PRAGMA cipher_version rows: ${pragma.length}; sqlite3mc_version(): $vendorVersion',
    );
    expect(requireNativeCipher(db), isNotEmpty);
  });

  test('cipher absence throws before any migration can run', () {
    final db = sqlite3.openInMemory();
    addTearDown(db.close);
    if (db.select('PRAGMA cipher_version').isEmpty) {
      final dir = Directory.systemTemp.createTempSync('bagatelle-sqlite-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/must-not-exist.sqlite');
      expect(
        () => openNativeEncryptedDatabase(file.path, Uint8List(32)),
        throwsStateError,
      );
      expect(file.existsSync(), isFalse);
    } else {
      // Test the actual application branch using the same enforcement function.
      expect(requireNativeCipher(db), isNotEmpty);
    }
  });

  test('native bootstrap encrypts the file and rejects a wrong key', () {
    final dir = Directory.systemTemp.createTempSync('bagatelle-sqlite-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = '${dir.path}/proof.sqlite';
    final key = Uint8List.fromList(List.filled(32, 0x31));
    final wrong = Uint8List.fromList(List.filled(32, 0x32));
    _proveEncryption(path, key, wrong, openNativeEncryptedDatabase);
  });

  test('sqlite3mc hook diagnostic: encryption works independently of the startup gate', () {
    // This is not the production bootstrap path and cannot satisfy the gate.
    final probe = sqlite3.openInMemory();
    addTearDown(probe.close);
    final version = probe
        .select('SELECT sqlite3mc_version()')
        .single
        .columnAt(0);
    expect(version, allOf(isA<String>(), isNotEmpty));
    final dir = Directory.systemTemp.createTempSync(
      'bagatelle-sqlite-diagnostic-',
    );
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = '${dir.path}/proof.sqlite';
    final key = Uint8List.fromList(List.filled(32, 0x31));
    final wrong = Uint8List.fromList(List.filled(32, 0x32));
    _proveEncryption(path, key, wrong, (path, key) {
      final db = sqlite3.open(path);
      try {
        final hex = key
            .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
            .join();
        db.execute('PRAGMA key = "x\'$hex\'"');
        db.select('SELECT name FROM sqlite_schema LIMIT 1');
        return db;
      } on Object {
        db.close();
        rethrow;
      }
    });
  });
}

void _proveEncryption(
  String path,
  Uint8List key,
  Uint8List wrong,
  Database Function(String, Uint8List) open,
) {
  final created = open(path, key);
  try {
    created.execute('CREATE TABLE proof (value TEXT NOT NULL)');
    created.execute("INSERT INTO proof VALUES ('encrypted')");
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
  final reopened = open(path, key);
  try {
    expect(
      reopened.select('SELECT value FROM proof').single['value'],
      'encrypted',
    );
  } finally {
    reopened.close();
  }
  expect(
    () => open(path, wrong).close(),
    throwsA(
      isA<SqliteException>().having(
        (error) => error.resultCode,
        'result code',
        SqlError.SQLITE_NOTADB,
      ),
    ),
  );
}
