part of '../workspace.dart';

enum PendingRepaymentStatus {
  waiting,
  writing,
  checking,
  uncertain,
  needsReview,
  failed,
  posted,
  undone,
}

/// Prepared in memory only. No signer, relay or widget owns this declaration.
final class PendingRepayment {
  PendingRepayment({
    required this.group,
    required this.actor,
    required this.expectation,
    required this.record,
    this.opening,
    this.privateReference,
  });

  final GroupId group;
  final MemberId actor;
  final SettlementExpectation expectation;
  final SettlementRecorded record;
  String? _authorPublicKey;
  final FieldOpening? opening;
  final String? privateReference;
  bool get hasProof => record.evidence != null || privateReference != null;
  PendingRepaymentStatus _status = PendingRepaymentStatus.waiting;
  PendingRepaymentStatus get status => _status;
  bool get canUndo =>
      status == PendingRepaymentStatus.waiting ||
      status == PendingRepaymentStatus.needsReview ||
      status == PendingRepaymentStatus.failed;
  Object? _writeError;
  Object? get writeError => _writeError;
  bool _privateReferenceFailed = false;
  bool get privateReferenceFailed => _privateReferenceFailed;
  String? _counterparty;
  String get counterparty =>
      _counterparty ??
      (actor == record.payerId ? record.payeeId : record.payerId).value;
  String? _groupTitle;
  String? get groupTitle => _groupTitle;
  final _elapsed = Stopwatch();
  Duration get timeLeft => PendingRepaymentOwner.window - _elapsed.elapsed;
  bool _announced = false;
}

typedef RepaymentStage = Future<bool> Function(
  PendingRepayment draft, {
  PendingRepayment? replacing,
  required bool flushImmediately,
});

/// A workspace-wide, unsigned undo window. Once flushing starts, undo cannot
/// race a write. A rejected or failed write never consumes the user's draft.
final class PendingRepaymentOwner {
  PendingRepaymentOwner._(this._workspace);

  static const window = Duration(seconds: 8);
  static const _referenceWriteBudget = Duration(seconds: 1);
  static const _reconciliationReadBudget = Duration(seconds: 1);
  final GroupWorkspace _workspace;
  final _updates = StreamController<PendingRepayment>.broadcast();
  Stream<PendingRepayment> get changes => _updates.stream;
  final _referenceUpdates = StreamController<GroupId>.broadcast();
  final _failedReferences = <(GroupId, OpId), String>{};
  final _retryingReferences = <GroupId>{};
  Stream<GroupId> get referenceChanges => _referenceUpdates.stream;

  bool hasPrivateReferenceFailure(GroupId group) =>
      _failedReferences.keys.any((key) => key.$1 == group);

  Future<bool> savePrivateReference(
    GroupId group,
    OpId opId,
    String reference,
  ) async {
    final elapsed = Stopwatch()..start();
    for (var attempt = 0; attempt < 2; attempt++) {
      final remaining = _referenceWriteBudget - elapsed.elapsed;
      if (remaining <= Duration.zero) break;
      try {
        await _workspace
            .storePrivateReference(group, opId, reference)
            .timeout(remaining);
        return true;
      } on TimeoutException {
        // A late completion can only save the same reference under the same
        // operation ID. Leave recovery to the bounded shutdown or user retry.
        break;
      } on Object {
        // Accounting succeeded. Keep the reference private and retryable.
      }
    }
    if (!_closed) {
      _failedReferences[(group, opId)] = reference;
      _referenceUpdates.add(group);
    }
    return false;
  }

  Future<void> retryPrivateReference(GroupId group) async {
    if (_closed || !_retryingReferences.add(group)) return;
    try {
      final key = _failedReferences.keys
          .where((key) => key.$1 == group)
          .firstOrNull;
      if (key == null) return;
      await _workspace.storePrivateReference(
        group,
        key.$2,
        _failedReferences[key]!,
      );
      _failedReferences.remove(key);
    } on Object {
      // Retain the value for the next explicit retry without logging it.
    } finally {
      _retryingReferences.remove(group);
      if (!_closed) _referenceUpdates.add(group);
    }
  }

  PendingRepayment? _active;
  PendingRepayment? get active => _active;
  Timer? _timer;
  Future<bool>? _write;
  Future<void>? _preparation;
  bool _acceptingPreparations = true;
  bool _queuing = false;
  bool _closed = false;
  int _flushGeneration = 0;

  PendingRepaymentStatus? requestBlockStatus(
    GroupId group,
    SuggestedTransfer transfer,
  ) {
    final pending = _active;
    return pending != null &&
            pending.group == group &&
            pending.record.pocket == transfer.pocket &&
            pending.record.payerId == transfer.debtorId &&
            pending.record.payeeId == transfer.creditorId
        ? pending.status
        : null;
  }

  bool blocksRequest(GroupId group, SuggestedTransfer transfer) =>
      requestBlockStatus(group, transfer) != null;

  void guardRequest(GroupId group, SuggestedTransfer transfer) {
    if (requestBlockStatus(group, transfer) case final status?) {
      throw PendingRepaymentBlocksRequest(status);
    }
  }

  bool takeAnnouncement(PendingRepayment draft) {
    if (draft._announced ||
        !identical(_active, draft) ||
        draft.status != PendingRepaymentStatus.waiting) {
      return false;
    }
    draft._announced = true;
    return true;
  }

  /// Takes ownership before any asynchronous preparation can outlive the
  /// workspace. A concurrent call is rejected, not silently queued.
  Future<bool>? prepare(Future<bool> Function(RepaymentStage) action) {
    if (!_acceptingPreparations || _preparation != null) return null;
    final done = Completer<void>();
    _preparation = done.future;
    final generation = _flushGeneration;
    return Future.sync(
      () => action(
        (draft, {replacing, required flushImmediately}) => _stage(
          draft,
          replacing: replacing,
          flushImmediately: flushImmediately,
          generation: generation,
        ),
      ),
    ).whenComplete(() {
      _preparation = null;
      done.complete();
    });
  }

  Future<bool> _stage(
    PendingRepayment draft, {
    PendingRepayment? replacing,
    required bool flushImmediately,
    required int generation,
  }) async {
    if (_closed || _queuing) return false;
    _queuing = true;
    try {
      final previous = _active;
      if (previous != null) {
        if (identical(previous, replacing)) {
          if (previous.status != PendingRepaymentStatus.needsReview &&
              previous.status != PendingRepaymentStatus.failed) {
            return false;
          }
        } else {
          if (previous.status == PendingRepaymentStatus.waiting &&
              previous.group == draft.group &&
              previous.record.pocket == draft.record.pocket &&
              previous.record.payerId == draft.record.payerId &&
              previous.record.payeeId == draft.record.payeeId &&
              previous.expectation.owed == draft.expectation.owed &&
              previous.record.amountDischarged ==
                  draft.record.amountDischarged) {
            return false;
          }
          if (!await _flush()) return false;
        }
      }
      if (replacing != null && !identical(previous, replacing)) return false;
      final local = await _workspace.ledger.readLocalGroup(draft.group);
      final names = await _workspace.names(draft.group, local: local);
      draft._groupTitle = local?.localTitle;
      draft._counterparty =
          names[draft.actor == draft.record.payerId
              ? draft.record.payeeId
              : draft.record.payerId];
      final latest = await _workspace.project(draft.group);
      _workspace.checkSettlement(latest, draft.expectation);
      draft._authorPublicKey = await _workspace.memberPublicKey(
        draft.group,
        draft.actor,
      );
      if (_closed || (replacing != null && !identical(_active, replacing))) {
        return false;
      }
      _active = draft;
      draft._elapsed.start();
      _emit(draft, PendingRepaymentStatus.waiting);
      _timer = Timer(window, () => unawaited(flush()));
      if (flushImmediately || generation != _flushGeneration) {
        unawaited(_flush());
      }
      return true;
    } finally {
      _queuing = false;
    }
  }

  bool undo(PendingRepayment draft) {
    if (!identical(draft, _active) || !draft.canUndo) {
      return false;
    }
    _timer?.cancel();
    _active = null;
    _emit(draft, PendingRepaymentStatus.undone);
    return true;
  }

  Future<bool> flush() {
    _flushGeneration++;
    return _flush();
  }

  Future<bool> _flush() {
    if (_write case final writing?) return writing;
    final draft = _active;
    if (draft == null) return Future.value(true);
    if (draft.status == PendingRepaymentStatus.uncertain) {
      return _write = _reconcile(draft).whenComplete(() => _write = null);
    }
    if (draft.status != PendingRepaymentStatus.waiting) {
      return Future.value(false);
    }
    _timer?.cancel();
    _emit(draft, PendingRepaymentStatus.writing);
    return _write = _commit(draft).whenComplete(() => _write = null);
  }

  void _emit(PendingRepayment draft, PendingRepaymentStatus status) {
    draft._status = status;
    if (!_closed) _updates.add(draft);
  }

  ({SignedLedgerOp? op, bool conflictingId}) _findWritten(
    Iterable<SignedLedgerOp> journal,
    PendingRepayment draft,
  ) {
    final expected = LedgerOpCodec.encodePayloadForSigning(draft.record);
    var conflictingId = false;
    for (final candidate in journal) {
      if (candidate.payload case final SettlementRecorded record
          when record.settlementId == draft.record.settlementId) {
        if (candidate.authorXOnlyPubkeyHex == draft._authorPublicKey &&
            LedgerOpCodec.encodePayloadForSigning(record) == expected) {
          return (op: candidate, conflictingId: false);
        }
        conflictingId = true;
      }
    }
    return (op: null, conflictingId: conflictingId);
  }

  Future<bool> _reconcile(PendingRepayment draft) async {
    _emit(draft, PendingRepaymentStatus.checking);
    final ({SignedLedgerOp? op, bool conflictingId}) written;
    try {
      // A persisted core can be absent from the effective projection. Use
      // the exact authored declaration in the journal to settle ambiguity.
      // The timeout discards late results; only a fresh read can
      // resolve an uncertain draft. No write or Undo can race this lookup.
      final rows = await _workspace.ledger
          .readOps(draft.group)
          .timeout(_reconciliationReadBudget);
      written = _findWritten(rows.map((row) => row.op), draft);
    } on Object {
      _emit(draft, PendingRepaymentStatus.uncertain);
      return false;
    }
    if (written.op case final op?) {
      _workspace._localWriteChanged(draft.group);
      return _finishWritten(draft, op);
    }
    _emit(
      draft,
      draft.writeError is SettlementDebtChanged ||
              draft.writeError is SettlementRequestChanged ||
              written.conflictingId
          ? PendingRepaymentStatus.needsReview
          : PendingRepaymentStatus.failed,
    );
    return false;
  }

  Future<bool> _commit(PendingRepayment draft) async {
    final SignedLedgerOp op;
    try {
      // Stable declaration ID also lets a retry locate a write whose result
      // was lost after persistence. Never sign another operation in that case.
      op = await _workspace._serial(() async {
        final projection = await _workspace.project(draft.group);
        final written = _findWritten(projection.orderedOps, draft);
        if (written.op case final posted?) return posted;
        if (written.conflictingId) throw const SettlementRequestChanged();
        final member = await _workspace.currentMember(draft.group);
        if (member != draft.actor) throw const SettlementRequestChanged();
        return _workspace._append(
          draft.group,
          draft.record,
          member: draft.actor,
          projection: projection,
          openings: {?draft.opening?.fieldId: ?draft.opening},
          settlementExpectation: draft.expectation,
        );
      });
    } on Object catch (error) {
      draft._writeError = error;
      return _reconcile(draft);
    }
    return _finishWritten(draft, op);
  }

  Future<bool> _finishWritten(PendingRepayment draft, SignedLedgerOp op) async {
    if (draft.privateReference case final reference?) {
      draft._privateReferenceFailed = !await savePrivateReference(
        draft.group,
        op.opId,
        reference,
      );
    }
    _active = null;
    _emit(draft, PendingRepaymentStatus.posted);
    return true;
  }

  Future<void> _finishBeforeClose() async {
    _acceptingPreparations = false;
    await _preparation;
    await flush();
    if (_active?.status == PendingRepaymentStatus.uncertain) await _flush();
    final elapsed = Stopwatch()..start();
    for (final entry in _failedReferences.entries.toList()) {
      final (group, id) = entry.key;
      if (_retryingReferences.contains(group)) continue;
      final remaining = _referenceWriteBudget - elapsed.elapsed;
      if (remaining <= Duration.zero) break;
      try {
        await _workspace
            .storePrivateReference(group, id, entry.value)
            .timeout(remaining);
        _failedReferences.remove(entry.key);
      } on TimeoutException {
        break;
      } on Object {
        // No second shutdown attempt and no logging of private material.
      }
    }
  }

  Future<void> _close() async {
    _closed = true;
    _timer?.cancel();
    _failedReferences.clear();
    await _referenceUpdates.close();
    await _updates.close();
  }
}
