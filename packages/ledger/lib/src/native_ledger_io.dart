import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:primitives/primitives.dart';
import 'package:sqlite3/sqlite3.dart';

QueryExecutor openNativeLedger(
  String path,
  Uint8List key32, {
  required bool worker,
}) {
  final key = DatabaseKey32(key32);
  final file = File(path);
  if (worker) {
    return NativeDatabase.createInBackground(
      file,
      readPool: 0,
      enableMigrations: false,
      setup: (handle) => _keyAndConfigure(handle, key),
    );
  }
  final created = !file.existsSync();
  if (created) file.createSync(exclusive: true);
  Database? handle;
  try {
    final opened = handle = sqlite3.open(path, mode: OpenMode.readWrite);
    _keyAndConfigure(opened, key);
    return NativeDatabase.opened(opened);
  } on Object {
    handle?.close();
    if (created && file.existsSync() && file.lengthSync() == 0) {
      file.deleteSync();
    }
    rethrow;
  }
}

void _keyAndConfigure(Database handle, DatabaseKey32 key) {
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
  handle.execute('PRAGMA busy_timeout = 5000;');
  handle.execute('PRAGMA synchronous = FULL;');
  if (_scalar(handle, 'PRAGMA journal_mode = WAL;') != 'wal') {
    throw StateError('Ledger requires WAL journal mode');
  }
}

Object? _scalar(Database db, String sql) {
  final rows = db.select(sql);
  return rows.isEmpty ? null : rows.single.columnAt(0);
}
