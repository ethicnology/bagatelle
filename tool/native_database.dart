import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart';

/// Opens a native database before migrations; closes it on any bootstrap error.
Database openNativeEncryptedDatabase(String path, Uint8List key32) {
  if (key32.length != 32) {
    throw ArgumentError('Expected a 32-byte database key');
  }
  final probe = sqlite3.openInMemory();
  try {
    requireNativeCipher(probe);
  } finally {
    probe.close();
  }
  final db = sqlite3.open(path);
  try {
    final hex = key32
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    try {
      db.execute('PRAGMA key = "x\'$hex\'"');
    } on SqliteException {
      // sqlite3 exceptions can contain the SQL text, including the key.
      throw StateError('SQLite rejected key initialization');
    }
    db.select('SELECT name FROM sqlite_schema LIMIT 1');
    return db;
  } on Object {
    db.close();
    rethrow;
  }
}

/// Does not accept a vendor version function as a substitute for this pragma.
String requireNativeCipher(Database db) {
  final rows = db.select('PRAGMA cipher_version');
  final Object? version = rows.isEmpty ? null : rows.first.columnAt(0);
  if (version is! String || version.trim().isEmpty) {
    throw StateError(
      'Missing PRAGMA cipher_version; refusing to open the database',
    );
  }
  return version;
}
