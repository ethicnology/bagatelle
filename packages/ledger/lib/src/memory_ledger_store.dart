part of 'ledger_database.dart';

/// Journal with the same validation and forward-redaction contract as SQLite.
/// The optional sink must commit a complete snapshot atomically. Pass its
/// authenticated read when a failed call can leave the commit unconfirmed.
final class MemoryLedgerStore implements GroupLedgerStore {
  MemoryLedgerStore({
    Future<void> Function(String)? persist,
    Future<String?> Function()? readPersisted,
  }) : this._(_newUuid(), {}, [], persist, readPersisted);

  MemoryLedgerStore._(
    this.instanceUuid,
    this._groups,
    this._ops,
    this._persist,
    this._readPersisted,
  );

  /// Set [trustedPreverified] only when the caller authenticated this local
  /// snapshot and knows it contains only previously verified operations.
  /// Never use it for imports, backups, or other untrusted data.
  factory MemoryLedgerStore.restore(
    String snapshot, {
    Future<void> Function(String)? persist,
    Future<String?> Function()? readPersisted,
    bool trustedPreverified = false,
  }) {
    if (jsonDecode(snapshot)
        case [
          1,
          final String uuid,
          final List<Object?> groups,
          final List<Object?> ops,
        ]
        when _uuidPattern.hasMatch(uuid)) {
      final metadata = <GroupId, LocalLedgerGroup>{};
      for (final row in groups) {
        if (row case [
          final String id,
          final String title,
          final String charter,
          final String refs,
          final int time,
        ]) {
          final groupId = GroupId.fromHex(id);
          metadata[groupId] = LocalLedgerGroup(
            groupId: groupId,
            localTitle: title,
            charterJson: charter,
            localPrivateRefsJson: refs,
            createdAtUtcMinute: time,
          );
        } else {
          throw const FormatException('Invalid local group');
        }
      }
      final journal = <StoredLedgerOp>[];
      final decode = trustedPreverified
          ? LedgerOpCodec.decodePreverifiedFromAuthenticatedStore
          : LedgerOpCodec.decode;
      for (final row in ops) {
        if (row
            case [
              final String id,
              final String core,
              final String signature,
              final String? openings,
              final int mask,
            ]
            when mask >= 0 && mask < (1 << CommitmentFieldId.values.length)) {
          final op = decode(
            base64Decode(core),
            declaredOpId: OpId.fromHex(id),
            signatureHex: signature,
          );
          journal.add(
            StoredLedgerOp._(
              journal.length + 1,
              LedgerOpEntry(op, openings: _decodeOpenings(openings, mask)),
              mask,
            ),
          );
        } else {
          throw const FormatException('Invalid journal entry');
        }
      }
      return MemoryLedgerStore._(
        uuid,
        metadata,
        journal,
        persist,
        readPersisted,
      );
    }
    throw const FormatException('Unsupported ledger snapshot');
  }

  @override
  final String instanceUuid;
  final Future<void> Function(String)? _persist;
  final Future<String?> Function()? _readPersisted;
  Map<GroupId, LocalLedgerGroup> _groups;
  List<StoredLedgerOp> _ops;
  Future<void> _tail = Future.value();
  bool _closed = false;
  ({
    String proposed,
    Map<GroupId, LocalLedgerGroup> groups,
    List<StoredLedgerOp> ops,
  })?
  _unconfirmed;
  Future<void>? _checkingSnapshot;

  String snapshot() => _encode(_groups, _ops);

  String _encode(
    Map<GroupId, LocalLedgerGroup> groups,
    List<StoredLedgerOp> ops,
  ) => jsonEncode([
    1,
    instanceUuid,
    [
      for (final group in groups.values)
        [
          group.groupId.toHex(),
          group.localTitle,
          group.charterJson,
          group.localPrivateRefsJson,
          group.createdAtUtcMinute,
        ],
    ],
    [
      for (final row in ops)
        [
          row.op.opId.toHex(),
          base64Encode(row.op.unsignedCoreBytes),
          row.op.signatureHex,
          _encodeOpenings(row.openings),
          row.redactedMask,
        ],
    ],
  ]);

  Future<void> _write(Future<void> Function() action) {
    if (_closed) return Future.error(StateError('Closed ledger'));
    final result = _tail.then((_) async {
      if (_checkDurableSnapshot() case final checking?) await checking;
      await action();
    });
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<void> _commit(
    Map<GroupId, LocalLedgerGroup> groups,
    List<StoredLedgerOp> ops,
  ) async {
    if (_persist case final persist?) {
      final proposed = _encode(groups, ops);
      try {
        await persist(proposed);
      } on Object {
        if (_readPersisted != null) {
          _unconfirmed = (proposed: proposed, groups: groups, ops: ops);
        }
        rethrow;
      }
    }
    _groups = groups;
    _ops = ops;
  }

  Future<void>? _checkDurableSnapshot() {
    final unconfirmed = _unconfirmed;
    if (unconfirmed == null) return null;
    return _checkingSnapshot ??= () async {
      try {
        final durable = await Future.sync(_readPersisted!)
            .timeout(const Duration(seconds: 1));
        if (_closed) throw StateError('Closed ledger');
        if (durable == unconfirmed.proposed) {
          _groups = unconfirmed.groups;
          _ops = unconfirmed.ops;
        } else if (durable != snapshot()) {
          // Do not expose stale rows or overwrite a snapshot we cannot match.
          throw StateError('Stored ledger snapshot could not be reconciled');
        }
        _unconfirmed = null;
      } finally {
        _checkingSnapshot = null;
      }
    }();
  }

  @override
  Future<void> saveLocalGroup(LocalLedgerGroup group) =>
      _write(() => _commit({..._groups, group.groupId: group}, _ops));

  @override
  Future<LocalLedgerGroup?> readLocalGroup(GroupId id) async {
    if (_checkDurableSnapshot() case final checking?) await checking;
    return _groups[id];
  }

  @override
  Future<List<LocalLedgerGroup>> listGroups() async {
    if (_checkDurableSnapshot() case final checking?) await checking;
    final groups = _groups.values.toList()
      ..sort((a, b) {
        final time = a.createdAtUtcMinute.compareTo(b.createdAtUtcMinute);
        return time == 0
            ? a.groupId.toHex().compareTo(b.groupId.toHex())
            : time;
      });
    return List.unmodifiable(groups);
  }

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
  }) {
    final input = entries.toList();
    return _write(() async {
      if (input.isEmpty && localGroupUpdate == null) return;
      var groups = _groups;
      if (localGroupUpdate case (final id, final update)) {
        final localGroup = update(_groups[id]);
        if (localGroup.groupId != id) {
          throw ArgumentError('Cannot change the local group ID');
        }
        groups = {..._groups, id: localGroup};
      }
      if (validate != null) {
        final group = input.single.op.groupId;
        _validateAppend(
          validate,
          _ops.where((row) => row.op.groupId == group).map((row) => row.op),
        );
      }
      final journal = _ops.toList();
      final indices = {
        for (var i = 0; i < journal.length; i++) journal[i].op.opId: i,
      };
      final changed = <GroupId>{};
      for (final entry in input) {
        final op = entry.op;
        changed.add(op.groupId);
        final verified = await CommitmentManager.verifyAndFilterOpenings(
          op,
          entry.openings,
        );
        final i = indices.putIfAbsent(op.opId, () => journal.length);
        if (i == journal.length) {
          journal.add(
            StoredLedgerOp._(i + 1, LedgerOpEntry(op, openings: verified), 0),
          );
        } else {
          final previous = journal[i];
          journal[i] = StoredLedgerOp._(
            previous.localSeq,
            LedgerOpEntry(
              previous.op,
              openings: {
                ...previous.openings,
                for (final item in verified.entries)
                  if (previous.redactedMask & _bit(item.key) == 0)
                    item.key: item.value,
              },
            ),
            previous.redactedMask,
          );
        }
      }
      for (final group in changed) {
        final projection = GroupProjector.project(
          journal.where((row) => row.op.groupId == group).map((row) => row.op),
        );
        for (final item in projection.redactedFields.entries) {
          final i = indices[item.key]!;
          final old = journal[i];
          var mask = old.redactedMask;
          for (final field in item.value) {
            mask |= _bit(field);
          }
          if (mask == old.redactedMask) continue;
          journal[i] = StoredLedgerOp._(
            old.localSeq,
            LedgerOpEntry(
              old.op,
              openings: {
                for (final item in old.openings.entries)
                  if (mask & _bit(item.key) == 0) item.key: item.value,
              },
            ),
            mask,
          );
        }
      }
      await _commit(groups, journal);
    });
  }

  @override
  Future<List<StoredLedgerOp>> readOps(
    GroupId groupId, {
    int afterLocalSeq = 0,
    int? limit,
  }) async {
    if (afterLocalSeq < 0 || (limit != null && limit < 1)) {
      throw ArgumentError('Invalid ledger journal range');
    }
    if (_checkDurableSnapshot() case final checking?) await checking;
    final rows = _ops.where(
      (row) => row.localSeq > afterLocalSeq && row.op.groupId == groupId,
    );
    return List.unmodifiable(limit == null ? rows : rows.take(limit));
  }

  @override
  Future<GroupProjection> project(GroupId id) async =>
      GroupProjector.project((await readOps(id)).map((row) => row.op));

  @override
  Future<void> close() async {
    _closed = true;
    await _tail;
    _unconfirmed = null;
    _groups.clear();
    _ops.clear();
  }
}
