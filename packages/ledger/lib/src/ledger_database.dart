import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:primitives/primitives.dart';

import 'commitment_manager.dart';
import 'group_projector.dart';
import 'journal_verifier.dart'
    if (dart.library.io) 'journal_verifier_native.dart';
import 'ledger_op.dart';
import 'native_ledger_stub.dart'
    if (dart.library.io) 'native_ledger_io.dart'
    as native;

part 'memory_ledger_store.dart';

/// Caller owns the path and key on native, or acquires its persistent Web
/// writer lock before handing off a Web executor. This owns the executor.
final class LedgerDatabase {
  LedgerDatabase._(this._sql, this.ledgerInstanceUuid);

  final _LedgerSql _sql;
  final String ledgerInstanceUuid;

  static Future<LedgerDatabase> open(QueryExecutor executor) =>
      _open(executor, canMigrate: true);

  /// Key, verify and initialize in foreground, then use a dedicated SQLite
  /// worker isolate. Neither open ever retries without encryption.
  static Future<LedgerDatabase> openNative(String path, Uint8List key32) async {
    final key = Uint8List.fromList(key32);
    try {
      final bootstrap = await open(
        native.openNativeLedger(path, key, worker: false),
      );
      await bootstrap.close();
      return await _open(
        native.openNativeLedger(path, key, worker: true),
        canMigrate: false,
      );
    } finally {
      key.fillRange(0, key.length, 0);
    }
  }

  static Future<LedgerDatabase> _open(
    QueryExecutor executor, {
    required bool canMigrate,
  }) async {
    final sql = _LedgerSql(executor, canMigrate: canMigrate);
    try {
      final version = await sql._meta('schema_version');
      if (version != '1') throw StateError('Unsupported ledger schema version');
      final uuid = await sql._meta('ledger_instance_uuid');
      if (uuid == null || _uuidPattern.firstMatch(uuid)?.end != uuid.length) {
        throw StateError('Invalid ledger instance UUID');
      }
      return LedgerDatabase._(sql, uuid);
    } on Object {
      await sql.close();
      rethrow;
    }
  }

  Future<void> close() => _sql.close();
}

final class LocalLedgerGroup {
  LocalLedgerGroup({
    required this.groupId,
    required this.localTitle,
    required this.charterJson,
    required this.localPrivateRefsJson,
    required this.createdAtUtcMinute,
  }) {
    CoarseHlc(createdAtUtcMinute, 0);
    if (jsonDecode(charterJson) is! Map<String, Object?> ||
        jsonDecode(localPrivateRefsJson) is! Map<String, Object?>) {
      throw const FormatException('Expected local JSON objects');
    }
  }
  final GroupId groupId;
  final String localTitle;
  final String charterJson;
  final String localPrivateRefsJson;
  final int createdAtUtcMinute;
}

/// Merge unit for live events, chunks and backups. Openings are untrusted any
/// time they arrive. A signed operation remains valid without them.
final class LedgerOpEntry {
  LedgerOpEntry(
    this.op, {
    Map<CommitmentFieldId, FieldOpening> openings = const {},
  }) : openings = Map.unmodifiable(openings);
  final SignedLedgerOp op;
  final Map<CommitmentFieldId, FieldOpening> openings;
}

final class StoredLedgerOp {
  const StoredLedgerOp._(this.localSeq, this.entry, this.redactedMask);
  final int localSeq;
  final LedgerOpEntry entry;
  final int redactedMask;
  SignedLedgerOp get op => entry.op;
  Map<CommitmentFieldId, FieldOpening> get openings => entry.openings;
}

enum LedgerAppendDecision { allow, reject }

/// Checks the journal under the writer lock, even for known cores receiving
/// new openings. Rejecting or throwing leaves the journal unchanged.
typedef LedgerAppendValidator = LedgerAppendDecision Function(
  Iterable<SignedLedgerOp> current,
);

void _validateAppend(
  LedgerAppendValidator? validate,
  Iterable<SignedLedgerOp> current,
) {
  if (validate?.call(current) == LedgerAppendDecision.reject) {
    throw StateError('Ledger append rejected');
  }
}

abstract interface class GroupLedgerStore {
  String get instanceUuid;
  Future<void> close();
  Future<void> saveLocalGroup(LocalLedgerGroup group);
  Future<LocalLedgerGroup?> readLocalGroup(GroupId id);
  Future<List<LocalLedgerGroup>> listGroups();
  Future<void> append(
    SignedLedgerOp op, {
    Map<CommitmentFieldId, FieldOpening> openings,
    LedgerAppendValidator? validate,
  });
  Future<void> merge(Iterable<LedgerOpEntry> entries);

  /// Merge a backup and its local metadata as a single durable change.
  Future<void> mergeWithLocalGroup(
    Iterable<LedgerOpEntry> entries,
    GroupId group,
    LocalLedgerGroup Function(LocalLedgerGroup?) update,
  );
  Future<List<StoredLedgerOp>> readOps(
    GroupId groupId, {
    int afterLocalSeq,
    int? limit,
  });
  Future<GroupProjection> project(GroupId id);
}

final class LedgerRepository implements GroupLedgerStore {
  LedgerRepository(this.database);
  final LedgerDatabase database;
  _LedgerSql get _sql => database._sql;
  final _verified = <OpId, SignedLedgerOp>{};
  final _reads = <(GroupId, int, int?), Future<List<StoredLedgerOp>>>{};

  @override
  String get instanceUuid => database.ledgerInstanceUuid;

  @override
  Future<void> close() async {
    await database.close();
    _verified.clear();
  }

  @override
  Future<void> saveLocalGroup(LocalLedgerGroup group) => _sql.customStatement(
    '''INSERT INTO groups
        (group_id, local_title, charter_json, local_private_refs_json, created_at_utc_min)
       VALUES (?, ?, ?, ?, ?)
       ON CONFLICT(group_id) DO UPDATE SET local_title = excluded.local_title,
          charter_json = excluded.charter_json,
          local_private_refs_json = excluded.local_private_refs_json''',
    [
      group.groupId.toHex(),
      group.localTitle,
      group.charterJson,
      group.localPrivateRefsJson,
      group.createdAtUtcMinute,
    ],
  );

  @override
  Future<LocalLedgerGroup?> readLocalGroup(GroupId id) async {
    final row = await _sql
        .customSelect(
          'SELECT * FROM groups WHERE group_id = ?',
          variables: [Variable(id.toHex())],
        )
        .getSingleOrNull();
    return row == null ? null : _decodeGroup(row);
  }

  @override
  Future<List<LocalLedgerGroup>> listGroups() async => List.unmodifiable(
    (await _sql
            .customSelect(
              'SELECT * FROM groups ORDER BY created_at_utc_min, group_id',
            )
            .get())
        .map(_decodeGroup),
  );

  LocalLedgerGroup _decodeGroup(QueryRow row) => LocalLedgerGroup(
    groupId: GroupId.fromHex(row.read<String>('group_id')),
    localTitle: row.read<String>('local_title'),
    charterJson: row.read<String>('charter_json'),
    localPrivateRefsJson: row.read<String>('local_private_refs_json'),
    createdAtUtcMinute: row.read<int>('created_at_utc_min'),
  );

  @override
  Future<void> append(
    SignedLedgerOp op, {
    Map<CommitmentFieldId, FieldOpening> openings = const {},
    LedgerAppendValidator? validate,
  }) => _merge([LedgerOpEntry(op, openings: openings)], validate: validate);

  @override
  Future<void> merge(Iterable<LedgerOpEntry> entries) => _merge(entries);

  @override
  Future<void> mergeWithLocalGroup(
    Iterable<LedgerOpEntry> entries,
    GroupId group,
    LocalLedgerGroup Function(LocalLedgerGroup?) update,
  ) => _merge(entries, localGroupUpdate: (group, update));

  Future<void> _merge(
    Iterable<LedgerOpEntry> entries, {
    LedgerAppendValidator? validate,
    (GroupId, LocalLedgerGroup Function(LocalLedgerGroup?))? localGroupUpdate,
  }) async {
    final byGroup = <GroupId, List<LedgerOpEntry>>{};
    for (final entry in entries.toList()) {
      final op = entry.op;
      final verified = await CommitmentManager.verifyAndFilterOpenings(
        op,
        entry.openings,
      );
      byGroup
          .putIfAbsent(op.groupId, () => [])
          .add(LedgerOpEntry(op, openings: verified));
    }
    if (byGroup.isEmpty && localGroupUpdate == null) return;
    final inserted = <OpId, SignedLedgerOp>{};
    await _sql.transaction(() async {
      LocalLedgerGroup? localGroup;
      if (localGroupUpdate case (final id, final update)) {
        localGroup = update(await readLocalGroup(id));
        if (localGroup.groupId != id) {
          throw ArgumentError('Cannot change the local group ID');
        }
      }
      for (final group in byGroup.entries) {
        final existing = await _readOps(group.key, 0, null);
        _validateAppend(validate, existing.map((stored) => stored.op));
        final known = {for (final stored in existing) stored.op.opId: stored};
        final arriving = <OpId, SignedLedgerOp>{};
        final newOpenings = <OpId, Map<CommitmentFieldId, FieldOpening>>{};
        for (final entry in group.value) {
          final op = entry.op;
          if (!known.containsKey(op.opId) && !arriving.containsKey(op.opId)) {
            arriving[op.opId] = op;
            await _sql.customStatement(
              'INSERT INTO ops (group_id, op_id, unsigned_core, signature) VALUES (?, ?, ?, ?)',
              [
                group.key.toHex(),
                op.opId.toHex(),
                op.unsignedCoreBytes,
                decodeLowerHex(op.signatureHex, length: 64),
              ],
            );
            inserted[op.opId] = op;
          }
          if (entry.openings.isNotEmpty) {
            newOpenings.putIfAbsent(op.opId, () => {}).addAll(entry.openings);
          }
        }
        final projection = GroupProjector.project([
          ...existing.map((stored) => stored.op),
          ...arriving.values,
        ]);
        // Apply redactions across the complete group, not only new entries:
        // an arriving parent can unblock an older, buffered redaction.
        for (final id in {
          ...projection.redactedFields.keys,
          ...newOpenings.keys,
        }) {
          final previous = known[id];
          final oldMask = previous?.redactedMask ?? 0;
          var mask = oldMask;
          for (final field
              in projection.redactedFields[id] ?? const <CommitmentFieldId>{}) {
            mask |= _bit(field);
          }
          final allowed = <CommitmentFieldId, FieldOpening>{
            ...?previous?.openings,
            ...?newOpenings[id],
          }..removeWhere((field, _) => mask & _bit(field) != 0);
          if (mask == oldMask &&
              allowed.length == (previous?.openings.length ?? 0) &&
              !allowed.keys.any(
                (field) => newOpenings[id]?.containsKey(field) ?? false,
              )) {
            continue;
          }
          await _sql.customStatement(
            'UPDATE ops SET openings_json = ?, redacted_mask = ? WHERE op_id = ?',
            [_encodeOpenings(allowed), mask, id.toHex()],
          );
        }
      }
      if (localGroup != null) await saveLocalGroup(localGroup);
    });
    // Reads spanning this commit may finish with the old snapshot. Do not
    // share them with a caller that starts after a completed write.
    _reads.removeWhere((range, _) => byGroup.containsKey(range.$1));
    _verified.addAll(inserted);
  }

  /// Read/export in journal order. Storage masks are always enforced even if
  /// a caller reads a page without the corresponding redaction core in it.
  @override
  Future<List<StoredLedgerOp>> readOps(
    GroupId groupId, {
    int afterLocalSeq = 0,
    int? limit,
  }) async {
    if (afterLocalSeq < 0 || (limit != null && limit < 1)) {
      throw ArgumentError('Invalid ledger journal range');
    }
    final range = (groupId, afterLocalSeq, limit);
    final pending = _reads[range];
    if (pending != null) return pending;
    final result = _readOps(groupId, afterLocalSeq, limit);
    _reads[range] = result;
    unawaited(
      result.then<void>(
        (_) => _finishRead(range, result),
        onError: (Object _, StackTrace _) => _finishRead(range, result),
      ),
    );
    return result;
  }

  void _finishRead(
    (GroupId, int, int?) range,
    Future<List<StoredLedgerOp>> result,
  ) {
    if (identical(_reads[range], result)) _reads.remove(range);
  }

  Future<List<StoredLedgerOp>> _readOps(
    GroupId groupId,
    int afterLocalSeq,
    int? limit,
  ) async {
    final rows = await _sql
        .customSelect(
          'SELECT * FROM ops WHERE group_id = ? AND local_seq > ? '
          'ORDER BY local_seq${limit == null ? '' : ' LIMIT ?'}',
          variables: [
            Variable(groupId.toHex()),
            Variable(afterLocalSeq),
            if (limit != null) Variable(limit),
          ],
        )
        .get();
    final missing = <JournalCore>[];
    final retained = <OpId, SignedLedgerOp>{};
    for (final row in rows) {
      final id = OpId.fromHex(row.read<String>('op_id'));
      final core = row.read<Uint8List>('unsigned_core');
      final signature = encodeLowerHex(row.read<Uint8List>('signature'));
      final cached = _verified[id];
      // IDs commit to the core, not the signature. Reuse only exact matches.
      if (cached != null &&
          cached.signatureHex == signature &&
          _sameCore(cached.unsignedCoreBytes, core)) {
        retained[id] = cached;
      } else {
        missing.add((id, core, signature));
      }
    }
    if (missing.isNotEmpty) {
      for (final op in await verifyJournalBatch(missing)) {
        retained[op.opId] = op;
      }
    }
    return List.unmodifiable(
      rows.map((row) {
        final id = OpId.fromHex(row.read<String>('op_id'));
        final op = retained[id]!;
        if (op.groupId != groupId) {
          throw const FormatException('Invalid stored ledger group');
        }
        _verified[id] = op;
        final mask = row.read<int>('redacted_mask');
        return StoredLedgerOp._(
          row.read<int>('local_seq'),
          LedgerOpEntry(
            op,
            openings: _decodeOpenings(
              row.readNullable<String>('openings_json'),
              mask,
            ),
          ),
          mask,
        );
      }),
    );
  }

  @override
  Future<GroupProjection> project(GroupId id) async =>
      GroupProjector.project((await readOps(id)).map((stored) => stored.op));
}

bool _sameCore(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

const _schema = [
  '''CREATE TABLE IF NOT EXISTS ledger_meta (
       key TEXT PRIMARY KEY NOT NULL, value TEXT NOT NULL)''',
  '''CREATE TABLE IF NOT EXISTS groups (
       group_id TEXT PRIMARY KEY NOT NULL,
       local_title TEXT NOT NULL,
       charter_json TEXT NOT NULL,
       local_private_refs_json TEXT NOT NULL,
       created_at_utc_min INTEGER NOT NULL)''',
  '''CREATE TABLE IF NOT EXISTS ops (
       local_seq INTEGER PRIMARY KEY AUTOINCREMENT,
       group_id TEXT NOT NULL,
       op_id TEXT NOT NULL UNIQUE,
       unsigned_core BLOB NOT NULL,
       signature BLOB NOT NULL,
       openings_json TEXT,
       redacted_mask INTEGER NOT NULL DEFAULT 0)''',
  'CREATE INDEX IF NOT EXISTS ops_group_seq ON ops(group_id, local_seq)',
];

final class _LedgerSql extends GeneratedDatabase {
  _LedgerSql(super.executor, {required this.canMigrate});

  final bool canMigrate;

  @override
  int get schemaVersion => 1;

  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (_) async {
      if (!canMigrate) {
        throw StateError('Ledger must be initialized in foreground');
      }
      for (final statement in _schema) {
        await customStatement(statement);
      }
      await customStatement(
        'INSERT OR IGNORE INTO ledger_meta (key, value) VALUES (?, ?), (?, ?)',
        ['ledger_instance_uuid', _newUuid(), 'schema_version', '1'],
      );
    },
    onUpgrade: (_, from, to) =>
        throw StateError('Unsupported ledger migration'),
  );

  Future<String?> _meta(String key) async => (await customSelect(
    'SELECT value FROM ledger_meta WHERE key = ?',
    variables: [Variable(key)],
  ).getSingleOrNull())?.read<String>('value');
}

final _uuidPattern = RegExp(
  r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
);

String _newUuid() {
  final random = Random.secure();
  final bytes = Uint8List.fromList(
    List.generate(16, (_) => random.nextInt(256)),
  );
  bytes[6] = (bytes[6] & 15) | 0x40;
  bytes[8] = (bytes[8] & 63) | 0x80;
  final hex = encodeLowerHex(bytes);
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

int _bit(CommitmentFieldId field) => 1 << (field.wireId - 1);

String? _encodeOpenings(Map<CommitmentFieldId, FieldOpening> openings) =>
    openings.isEmpty
    ? null
    : jsonEncode({
        for (final field in CommitmentFieldId.values)
          if (openings[field] case final opening?)
            field.wireId.toString(): [
              encodeLowerHex(opening.salt32),
              opening.value,
            ],
      });

Map<CommitmentFieldId, FieldOpening> _decodeOpenings(String? json, int mask) {
  if (json == null) return const {};
  final Object? decoded;
  try {
    decoded = jsonDecode(json);
  } on FormatException {
    return const {};
  }
  if (decoded is! Map<String, Object?>) return const {};
  final openings = <CommitmentFieldId, FieldOpening>{};
  for (final field in CommitmentFieldId.values) {
    if (mask & _bit(field) != 0) continue;
    if (decoded[field.wireId.toString()] case [
      final String salt,
      final String value,
    ]) {
      try {
        openings[field] = FieldOpening(
          fieldId: field,
          salt32: decodeLowerHex(salt, length: 32),
          value: value,
        );
      } on FormatException {
        continue;
      }
    }
  }
  return openings;
}
