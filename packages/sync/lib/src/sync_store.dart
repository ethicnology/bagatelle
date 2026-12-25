import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';

import 'native_sync_stub.dart'
    if (dart.library.io) 'native_sync_io.dart'
    as native;
import 'payloads.dart';

/// Sync metadata is not a source of truth for ledger operations. For a
/// persistent Web executor the caller must hold the origin's writer lock.
final class SyncStore {
  SyncStore._(this._sql, this._memory, this._persist);

  /// Volatile in-memory progress, including on Web without WASM SQLite.
  SyncStore.memory({
    Map<String, String> initial = const {},
    Future<void> Function(Map<String, String>)? persist,
  }) : this._(null, Map.of(initial), persist);

  /// A true SQLite memory database on VM, or [open] with a Web executor.
  static Future<SyncStore> openNativeMemory() =>
      open(native.openNativeSyncMemory());

  static Future<SyncStore> open(QueryExecutor executor) =>
      _open(executor, canMigrate: true, nativeFile: false);

  static Future<SyncStore> openNative(
    String path,
    BagatelleKeyManager keys,
  ) async {
    final key = await keys.getOrCreateDatabaseKey(DatabaseSlot.sync);
    final foreground = await _open(
      native.openNativeSync(path, key, worker: false),
      canMigrate: true,
      nativeFile: true,
    );
    await foreground.close();
    return _open(
      native.openNativeSync(path, key, worker: true),
      canMigrate: false,
      nativeFile: true,
    );
  }

  static Future<SyncStore> _open(
    QueryExecutor executor, {
    required bool canMigrate,
    required bool nativeFile,
  }) async {
    final sql = _SyncSql(
      executor,
      canMigrate: canMigrate,
      nativeFile: nativeFile,
    );
    try {
      await sql.customSelect('SELECT count(*) FROM sync_meta').getSingle();
      return SyncStore._(sql, {}, null);
    } on Object {
      await sql.close();
      rethrow;
    }
  }

  final _SyncSql? _sql;
  Map<String, String> _memory;
  final Future<void> Function(Map<String, String>)? _persist;
  final _claimed = <String>{};
  Future<void> _tail = Future.value();

  void claim(GroupId group) {
    if (!_claimed.add(group.toHex())) {
      throw StateError('A group sync engine is already active');
    }
  }

  void release(GroupId group) => _claimed.remove(group.toHex());

  /// Guard every ledger-derived cursor before reading it. Never clear writer
  /// reservations here: a cursor reset must not make old timestamps reusable.
  Future<bool> observeLedger(String uuid) => _run(() async {
    final sql = _sql;
    if (sql == null) {
      if (_memory['uuid'] == uuid) return false;
      final next = Map.of(_memory)
        ..removeWhere((key, _) => key.startsWith('cursor/'))
        ..['uuid'] = uuid;
      await _saveMemory(next);
      return true;
    }
    return sql.transaction(() async {
      final row = await sql
          .customSelect(
            "SELECT value FROM sync_meta WHERE key = 'observed_ledger_uuid'",
          )
          .getSingleOrNull();
      if (row?.read<String>('value') == uuid) return false;
      await sql.customStatement(
        "DELETE FROM sync_meta WHERE key LIKE 'cursor/%'",
      );
      await sql.customStatement(
        "INSERT OR REPLACE INTO sync_meta (key, value) VALUES ('observed_ledger_uuid', ?)",
        [uuid],
      );
      return true;
    });
  });

  Future<JsonObject> readCursor(GroupId group) =>
      _read('cursor/${group.toHex()}');
  Future<JsonObject> readWriter(GroupId group) =>
      _read('writer/${group.toHex()}');

  Future<void> writeCursor(GroupId group, JsonObject cursor) =>
      _run(() => _put('cursor/${group.toHex()}', jsonEncode(cursor)));

  /// Atomically reserves the timestamp, sequence and exact signed event to
  /// retry. All store commands wait while synchronous mode is temporarily FULL.
  Future<int> writeWriter(
    GroupId group,
    JsonObject writer, {
    required int expectedRevision,
    bool reserve = false,
  }) => _run(() async {
    final key = 'writer/${group.toHex()}';
    final sql = _sql;
    Future<int> write() async {
      final saved = await _get(key);
      if ((saved['revision'] as int? ?? 0) != expectedRevision) {
        throw StateError('Stale sync writer reservation');
      }
      final revision = expectedRevision + 1;
      await _put(key, jsonEncode({...writer, 'revision': revision}));
      return revision;
    }

    if (sql == null) return write();
    if (!reserve || !sql.nativeFile) return sql.transaction(write);
    await sql.customStatement('PRAGMA synchronous = FULL');
    try {
      return await sql.transaction(write);
    } finally {
      await sql.customStatement('PRAGMA synchronous = NORMAL');
    }
  });

  Future<JsonObject> _read(String key) => _run(() => _get(key));

  Future<JsonObject> _get(String key) async {
    final sql = _sql;
    final value = sql == null
        ? _memory[key]
        : (await sql
                  .customSelect(
                    'SELECT value FROM sync_meta WHERE key = ?',
                    variables: [Variable(key)],
                  )
                  .getSingleOrNull())
              ?.read<String>('value');
    return value == null
        ? <String, Object?>{}
        : jsonDecode(value) as JsonObject;
  }

  Future<void> _put(String key, String value) async {
    if (_sql case final sql?) {
      await sql.customStatement(
        'INSERT OR REPLACE INTO sync_meta (key, value) VALUES (?, ?)',
        [key, value],
      );
    } else {
      await _saveMemory({..._memory, key: value});
    }
  }

  Future<void> _saveMemory(Map<String, String> next) async {
    if (_persist case final persist?) await persist(Map.unmodifiable(next));
    _memory = next;
  }

  Future<T> _run<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<void> close() => _run(() async {
    if (_claimed.isNotEmpty) throw StateError('Close group sync engines first');
    _memory.clear();
    await _sql?.close();
  });
}

final class _SyncSql extends GeneratedDatabase {
  _SyncSql(
    super.executor, {
    required this.canMigrate,
    required this.nativeFile,
  });

  final bool canMigrate;
  final bool nativeFile;

  @override
  int get schemaVersion => 1;

  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (_) async {
      if (!canMigrate) throw StateError('Initialize sync in foreground first');
      await customStatement(
        'CREATE TABLE IF NOT EXISTS sync_meta '
        '(key TEXT PRIMARY KEY NOT NULL, value TEXT NOT NULL)',
      );
    },
    onUpgrade: (_, _, _) => throw StateError('Unsupported sync migration'),
  );
}
