import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:primitives/primitives.dart';
import 'package:sqlite3/sqlite3.dart';

QueryExecutor openNativeSyncMemory() => NativeDatabase.memory();

QueryExecutor openNativeSync(
  String path,
  DatabaseKey32 key, {
  required bool worker,
}) {
  final file = File(path);
  if (worker) {
    return NativeDatabase.createInBackground(
      file,
      readPool: 0,
      enableMigrations: false,
      setup: (handle) => _configure(handle, key),
    );
  }
  final created = !file.existsSync();
  if (created) file.createSync(exclusive: true);
  Database? handle;
  try {
    final opened = handle = sqlite3.open(path, mode: OpenMode.readWrite);
    _configure(opened, key);
    return NativeDatabase.opened(opened);
  } on Object {
    handle?.close();
    if (created && file.existsSync() && file.lengthSync() == 0) {
      file.deleteSync();
    }
    rethrow;
  }
}

void _configure(Database handle, DatabaseKey32 key) {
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
  handle.execute('PRAGMA busy_timeout = 5000');
  if (_scalar(handle, 'PRAGMA journal_mode = WAL') != 'wal') {
    throw StateError('Sync requires WAL');
  }
  handle.execute('PRAGMA synchronous = NORMAL');
}

Object? _scalar(Database db, String sql) {
  final rows = db.select(sql);
  return rows.isEmpty ? null : rows.single.columnAt(0);
}
