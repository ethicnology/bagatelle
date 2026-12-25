import 'dart:io';
import 'dart:typed_data';

import 'package:primitives/primitives.dart';
import 'package:sqlite3/sqlite3.dart';

/// Opens a native on-disk database before migrations. Requires an app-owned path.
Database openNativeEncryptedDatabase(String path, Uint8List key32) {
  final key = DatabaseKey32(key32);
  final file = File(path);
  // Create exclusively so cleanup never deletes a pre-existing empty database.
  final created = !file.existsSync();
  if (created) file.createSync(exclusive: true);
  Database? db;
  try {
    final handle = db = sqlite3.open(path, mode: OpenMode.readWrite);
    configureSqlite3Mc(
      key,
      probeScalar: (sql) {
        final probe = sqlite3.openInMemory();
        try {
          return _scalar(probe, sql);
        } finally {
          probe.close();
        }
      },
      queryScalar: (sql) => _scalar(handle, sql),
    );
    return handle;
  } on Object {
    db?.close();
    if (created && file.existsSync() && file.lengthSync() == 0) {
      file.deleteSync();
    }
    rethrow;
  }
}

Object? _scalar(Database db, String sql) {
  final rows = db.select(sql);
  return rows.isEmpty ? null : rows.single.columnAt(0);
}
