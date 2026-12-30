import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';
import 'package:sync/sync.dart';
import 'package:tricount/tricount.dart';

import 'ledger_signer_web.dart'
    if (dart.library.io) 'ledger_signer_native.dart';
import 'tricount_import.dart';
import 'tricount_lock_stub.dart'
    if (dart.library.io) 'tricount_lock_native.dart';
import 'tricount_worker_stub.dart'
    if (dart.library.io) 'tricount_worker_native.dart';

part 'settlement/pending_repayment.dart';
part 'tricount_persistence.dart';

typedef HistoricalQuote = Future<RateSnapshot?> Function(Currency, int);
typedef SpotQuote = Future<RateSnapshot?> Function(Currency);

enum GroupShareState {
  noUnsharedLocalWrites,
  unsharedLocalWrites,
  unknown,
  noRelayConfigured,
  temporarySession,
}

final class GroupWorkspace {
  GroupWorkspace({
    required this.ledger,
    required this.secrets,
    required this.keys,
    required this.syncStore,
    required this.historicalQuote,
    required this.spotQuote,
    this.spotQuoteCacheExpiry,
    required this.inviteBase,
    DateTime Function()? clock,
    this.temporary = false,
    this.demo = false,
    this.defaultRelays = const [],
    this.syncDebounce = const Duration(milliseconds: 500),
    this.deferredSyncRetry = const Duration(seconds: 15),
    this.openRelay = RelayConnection.new,
    this.synchronizeGroup,
    this.publishGroup,
  }) : clock = clock ?? DateTime.now {
    _shareChanges = syncStore.shareChanges.listen((group) {
      if (!_closing) _changes.add(group);
    });
  }

  final GroupLedgerStore ledger;
  final SecretsStore secrets;
  final BagatelleKeyManager keys;
  final SyncStore syncStore;
  final HistoricalQuote historicalQuote;
  final SpotQuote spotQuote;
  final DateTime? Function(Currency)? spotQuoteCacheExpiry;
  final Uri inviteBase;
  final DateTime Function() clock;
  final bool temporary;
  final bool demo;
  final List<Uri> defaultRelays;
  final Duration syncDebounce;
  final Duration deferredSyncRetry;
  final RelayConnection Function(Uri) openRelay;
  final Future<PublishResult> Function(GroupId group, {bool force})?
  synchronizeGroup;
  final Future<PublishResult> Function(GroupId group)? publishGroup;
  final _syncTimers = <GroupId, Timer>{};
  static const _publishStagger = Duration(milliseconds: 250);
  bool? _publicationForeground;
  int _publicationRevision = 0;
  Timer? _foregroundPoll;
  bool _foregroundManaged = false;
  GroupId? _foregroundGroup;
  int _foregroundRevision = 0;
  final _writeGen = <GroupId, int>{};
  final _syncedGen = <GroupId, int>{};
  final _activeTimes = <GroupId, int>{};
  final _transfers = Expando<Map<Pocket, List<SuggestedTransfer>>>();
  final _expenseOrder = Expando<List<ProjectedExpense>>();
  final _originalShares = Expando<Map<Pocket, Map<MemberId, BigInt>>>();
  final _channels = <GroupId, (GroupSyncEngine, List<RelayConnection>)>{};
  final _syncing = <GroupId, Future<PublishResult>>{};
  final _publishingOnly = <GroupId>{};
  final _prunedReservations = <GroupId, Set<MemberId>>{};
  final _projections = <GroupId, (List<SignedLedgerOp>, GroupProjection)>{};
  final _authorPublicKeys = <(GroupId, MemberId), (Bytes32, String)>{};
  final _changes = StreamController<GroupId>.broadcast();
  late final pendingRepayment = PendingRepaymentOwner._(this);
  late final StreamSubscription<GroupId> _shareChanges;
  Future<void>? _shareStartup;
  bool _sharePrepared = false;
  final _degradedGroups = <GroupId>{};
  final _activityFallback = <GroupId>{};
  var _lastActivityUnavailable = false;
  Future<void>? _tricountReconciliation;
  bool _tricountWriterPending = false;
  Stream<GroupId> get changes => _changes.stream;
  Future<void> _tail = Future.value();
  bool _closing = false;
  bool _acceptImports = true;
  final _preparingImports = <TricountImportCancellation>{};

  int get nowMinute => CoarseHlc.utcMinute(clock());

  List<SuggestedTransfer> transfers(
    GroupProjection projection,
    Pocket pocket,
  ) => (_transfers[projection] ??= {}).putIfAbsent(
    pocket,
    () => projection.simplifyPocketDebts(pocket),
  );

  RepaymentPreviewResult repaymentPreviewResult(
    GroupId group,
    GroupProjection projection,
  ) {
    final draft = pendingRepayment.active;
    if (draft == null ||
        draft.group != group ||
        (draft.status != PendingRepaymentStatus.waiting &&
            draft.status != PendingRepaymentStatus.writing)) {
      return RepaymentUnavailable.noDraft;
    }
    final result = projection.previewRepayment(
      draft.record,
      authorPublicKey: draft._authorPublicKey,
      causalParents: projection.appliedTips,
    );
    if (result is! RepaymentPreview) return result;
    try {
      checkSettlement(projection, draft.expectation);
      return result;
    } on SettlementDebtChanged {
      return result.addsPayment
          ? RepaymentUnavailable.inadmissible
          : RepaymentUnavailable.alreadyPosted;
    } on SettlementRequestChanged {
      return result.addsPayment
          ? RepaymentUnavailable.inadmissible
          : RepaymentUnavailable.alreadyPosted;
    }
  }

  RepaymentPreview? repaymentPreview(
    GroupId group,
    GroupProjection projection,
  ) => switch (repaymentPreviewResult(group, projection)) {
    final RepaymentPreview preview => preview,
    RepaymentUnavailable() => null,
  };

  Map<String, OpenSettlementRequest> offeredRequests(
    GroupProjection projection,
    RepaymentPreview? preview,
  ) => preview?.requests ?? projection.openSettlementRequests;

  List<SuggestedTransfer> offeredTransfers(
    GroupId group,
    GroupProjection projection,
    Pocket pocket,
  ) {
    final preview = repaymentPreview(group, projection);
    return preview?.pocket == pocket
        ? preview!.transfers
        : transfers(projection, pocket);
  }

  bool requestUsesUncountedDebt(
    GroupId group,
    GroupProjection projection,
    SuggestedTransfer transfer,
  ) {
    final preview = repaymentPreview(group, projection);
    if (preview == null || preview.pocket != transfer.pocket) return false;
    bool sameAmount(SuggestedTransfer candidate) =>
        candidate.debtorId == transfer.debtorId &&
        candidate.creditorId == transfer.creditorId &&
        candidate.amount == transfer.amount;
    return preview.transfers.any(sameAmount) &&
        !transfers(projection, transfer.pocket).any(sameAmount);
  }

  OpenSettlementRequest? settlementRequest(
    GroupProjection projection,
    SuggestedTransfer transfer, {
    String? id,
    RepaymentPreview? preview,
  }) {
    final requests = settlementRequests(projection, transfer, preview: preview);
    return id == null
        ? requests.firstOrNull
        : requests.where((item) => item.request.requestId == id).firstOrNull;
  }

  Iterable<OpenSettlementRequest> settlementRequests(
    GroupProjection projection,
    SuggestedTransfer transfer, {
    RepaymentPreview? preview,
  }) => offeredRequests(projection, preview).values.where(
    (item) =>
        item.request.debtorId == transfer.debtorId &&
        item.request.creditorId == transfer.creditorId &&
        item.request.pocket == transfer.pocket,
  );

  OpenSettlementRequest? checkSettlement(
    GroupProjection projection,
    SettlementExpectation expected, {
    RepaymentPreview? preview,
  }) {
    final transfer = expected.transfer;
    if (expected.disputedSource case final source?
        when !source.matches(projection, transfer)) {
      throw const SettlementRequestChanged();
    }
    final owed =
        (preview?.pocket == transfer.pocket
                ? preview!.transfers
                : transfers(projection, transfer.pocket))
            .where(
              (item) =>
                  item.debtorId == transfer.debtorId &&
                  item.creditorId == transfer.creditorId,
            )
            .firstOrNull
            ?.amount ??
        BigInt.zero;
    final request = expected.withoutRequest
        ? null
        : settlementRequest(
            projection,
            transfer,
            id: expected.request?.request.requestId,
            preview: preview,
          );
    if (request?.op.opId != expected.request?.op.opId ||
        request?.remainingAmount != expected.request?.remainingAmount) {
      throw const SettlementRequestChanged();
    }
    if (owed == BigInt.zero || owed != expected.owed) {
      throw SettlementDebtChanged(owed);
    }
    return request;
  }

  List<ProjectedExpense> expenses(GroupProjection projection) =>
      _expenseOrder[projection] ??= List.unmodifiable(
        projection.expenses.toList()..sort((a, b) {
          final date = b.expense.occurredAtUtcMinute.compareTo(
            a.expense.occurredAtUtcMinute,
          );
          return date == 0 ? a.rootOpId.compareTo(b.rootOpId) : date;
        }),
      );

  Map<MemberId, BigInt> stayShares(GroupProjection projection, Pocket pocket) {
    if (pocket == Pocket.sats ||
        (projection.genesis?.payload as GroupCreated?)?.accountingPolicy !=
            AccountingPolicy.satsStandardAtT0) {
      return projection.stayShareByPocket[pocket] ?? const {};
    }
    return (_originalShares[projection] ??= {}).putIfAbsent(pocket, () {
      final totals = <MemberId, BigInt>{};
      for (final item in projection.expenses) {
        final expense = item.expense;
        if (expense.pocket != pocket || expense.kind == ExpenseKind.advance) {
          continue;
        }
        final shares = SplitCalculator.previewMemberAmounts(
          allocationScopeId: item.effectiveOpId.toHex(),
          totalAmount: expense.amount,
          participants: expense.participants,
        );
        for (final entry in shares.entries) {
          totals[entry.key] =
              (totals[entry.key] ?? BigInt.zero) +
              (expense.kind == ExpenseKind.refund ? -entry.value : entry.value);
        }
      }
      return Map.unmodifiable(totals);
    });
  }

  Future<GroupId?> lastActiveGroup() async {
    await _ensureShareStartup();
    if (_lastActivityUnavailable) return null;
    try {
      final value = await secrets.read('workspace.v1/lastActiveGroupId');
      return value == null ? null : GroupId.fromHex(utf8.decode(value));
    } on Object {
      return null;
    }
  }

  Future<Map<String, String>> readUiPreferences() async {
    try {
      final raw = await secrets.read('workspace.v1/uiPreferences');
      if (raw == null) return const {};
      final decoded = jsonDecode(utf8.decode(raw));
      if (decoded is! Map) return const {};
      return {
        for (final entry in decoded.entries)
          if (entry.key is String && entry.value is String)
            entry.key as String: entry.value as String,
      };
    } on Object {
      return const {};
    }
  }

  Future<void> saveUiPreferences({
    required String brightness,
    required String bitcoinUnit,
    String? languageCode,
  }) async {
    await secrets.write(
      'workspace.v1/uiPreferences',
      utf8.encode(
        jsonEncode({
          'brightness': brightness,
          'bitcoinUnit': bitcoinUnit,
          'languageCode': ?languageCode,
        }),
      ),
    );
  }

  Future<void> activate(GroupId group) async {
    final now = clock().microsecondsSinceEpoch;
    await _serial(() async {
      try {
        await _write(group, 'activeAt', now);
        await secrets.write(
          'workspace.v1/lastActiveGroupId',
          utf8.encode(group.toHex()),
        );
        _activityFallback.remove(group);
        _lastActivityUnavailable = false;
        _activeTimes[group] = now;
      } on Object {
        _lastActivityUnavailable = true;
        _activeTimes.remove(group);
        _activityFallback.add(group);
      }
    });
  }

  Future<List<LocalLedgerGroup>> listGroups() async {
    await _ensureShareStartup();
    await _tryReconcileTricountImport();
    final groups = await ledger.listGroups();
    final dated = await Future.wait(
      groups.map(
        (group) async =>
            (group, _activeTimes[group.groupId] ??= await _activeTime(group)),
      ),
    );
    dated.sort((a, b) {
      final time = b.$2.compareTo(a.$2);
      return time == 0 ? a.$1.groupId.compareTo(b.$1.groupId) : time;
    });
    return [for (final item in dated) item.$1];
  }

  Future<int> _activeTime(LocalLedgerGroup group) async {
    try {
      if (!_activityFallback.contains(group.groupId)) {
        final active = await _read(group.groupId, 'activeAt') as int?;
        if (active != null) return active;
      }
    } on Object {
      // Activity is only a sort hint; the ledger creation time remains usable.
    }
    return group.createdAtUtcMinute * 60000000;
  }

  /// A degraded group stays readable until origin preparation succeeds again.
  Future<bool> isGroupDegraded(GroupId group) async {
    await _ensureShareStartup();
    return groupDegraded(group);
  }

  /// Current state after startup; [changes] announces any change to it.
  bool groupDegraded(GroupId group) => _degradedGroups.contains(group);

  void _markDegraded(GroupId group) {
    if (_degradedGroups.add(group) && !_closing) _changes.add(group);
  }

  void _requireWritable(GroupId group) {
    if (_degradedGroups.contains(group)) {
      throw StateError('Group storage is degraded');
    }
  }

  void scheduleSync(GroupId group, {Duration? delay}) {
    if (_closing || demo || _degradedGroups.contains(group)) return;
    _writeGen[group] = (_writeGen[group] ?? 0) + 1;
    _syncTimers.remove(group)?.cancel();
    _ensureSyncTimer(group, delay ?? syncDebounce);
  }

  void _ensureSyncTimer(GroupId group, Duration delay) {
    if (!_canPublishAutomatically || !_hasPendingPublication(group)) return;
    final cooldown = _channels[group]?.$1.pendingPublishDelay ?? Duration.zero;
    if (cooldown > delay) delay = cooldown;
    _syncTimers[group] ??= Timer(delay, () async {
      _syncTimers.remove(group);
      try {
        if (!_syncing.containsKey(group)) {
          await _publishPending(group, () => _canPublishAutomatically);
        }
      } on Object {
        _ensureSyncTimer(group, deferredSyncRetry);
      }
    });
  }

  bool _hasPendingPublication(GroupId group) =>
      (_syncedGen[group] ?? 0) < (_writeGen[group] ?? 0);

  bool get _canPublishAutomatically =>
      !_closing && !demo && _publicationForeground != false;

  /// Visibility controls discovery, not the queue of locally committed writes.
  void setForegroundSyncGroup(GroupId? group) {
    if (_closing || demo || (_foregroundManaged && _foregroundGroup == group)) {
      return;
    }
    if (_publicationForeground == null) setPublicationForeground(true);
    _foregroundManaged = true;
    _foregroundGroup = group;
    final revision = ++_foregroundRevision;
    _foregroundPoll?.cancel();
    _foregroundPoll = null;
    if (group != null) unawaited(_pollForeground(group, revision));
  }

  /// Start or resume dirty-group publishing, or give dirty groups one push
  /// when the app hides. No retry timer runs while the app is hidden.
  void setPublicationForeground(bool foreground) {
    if (_closing || demo || _publicationForeground == foreground) return;
    _publicationForeground = foreground;
    final revision = ++_publicationRevision;
    if (foreground) {
      _scheduleDirtyGroups();
      unawaited(_restorePendingPublications(revision));
    } else {
      for (final timer in _syncTimers.values) {
        timer.cancel();
      }
      _syncTimers.clear();
      unawaited(_pushOnHide(revision));
    }
  }

  void _scheduleDirtyGroups() {
    var index = 0;
    for (final group in _writeGen.keys) {
      if (_hasPendingPublication(group)) {
        _ensureSyncTimer(group, syncDebounce + _publishStagger * index++);
      }
    }
  }

  Future<void> _restorePendingPublications(int revision) async {
    bool active() =>
        _canPublishAutomatically && _publicationRevision == revision;
    try {
      if (_degradedGroups.isNotEmpty) {
        await _serial(() async {
          for (final group in _degradedGroups.toList()) {
            if (!active()) return;
            try {
              await _prepareLocalWrites(group);
              if (_degradedGroups.remove(group) && !_closing) {
                _changes.add(group);
              }
            } on Object {
              // Keep the group non-writable until preparation can be retried.
            }
          }
        });
      }
      for (final group in await ledger.listGroups()) {
        if (!active()) return;
        final id = group.groupId;
        try {
          final state = await shareState(id);
          if (!active()) return;
          if (state == GroupShareState.unsharedLocalWrites &&
              !_hasPendingPublication(id)) {
            _writeGen[id] = (_writeGen[id] ?? 0) + 1;
          }
        } on Object {
          // An unreadable group does not prevent the others from recovering.
        }
      }
      if (active()) _scheduleDirtyGroups();
    } on Object {
      // Known in-memory writes are already scheduled. Scan again on resume.
    }
  }

  Future<void> _pushOnHide(int revision) async {
    bool active() => !_closing && _publicationRevision == revision;
    final repaymentGroup = pendingRepayment.active?.group;
    final flush = pendingRepayment.flush().then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    Future<void> push(GroupId group) async {
      try {
        // An in-flight poll may have already covered this generation.
        try {
          await _syncing[group];
        } on Object {
          // Relay backoff still applies to the final publication attempt.
        }
        await _publishPending(group, active);
      } on Object {
        // The durable journal will be reconsidered on resume.
      }
    }

    for (final group in _writeGen.keys.toList()) {
      if (!active()) break;
      if (group != repaymentGroup && _hasPendingPublication(group)) {
        await push(group);
      }
    }
    await flush;
    if (active() && repaymentGroup != null) await push(repaymentGroup);
  }

  Future<void> _publishPending(GroupId group, bool Function() active) async {
    bool ready() => active() && _hasPendingPublication(group);
    if (!ready()) return;
    if ((await relays(group)).isEmpty || !ready()) return;
    await _synchronize(group, publishOnly: true, mayStart: ready);
  }

  Future<void> _pollForeground(GroupId group, int revision) async {
    bool active() =>
        _canPublishAutomatically && _foregroundRevision == revision;
    if (!active()) return;
    try {
      if ((await relays(group)).isNotEmpty && active()) {
        await _synchronize(group, mayStart: active);
      }
    } on Object {
      // Retry on cadence. The engine owns per-relay backoff and coalescing.
    } finally {
      if (active()) {
        final delay = _channels[group]?.$1.ordinaryPollDelay ?? Duration.zero;
        _foregroundPoll = Timer(
          delay > Duration.zero ? delay : GroupSyncEngine.defaultPollInterval,
          () => unawaited(_pollForeground(group, revision)),
        );
      }
    }
  }

  Future<GroupProjection> project(GroupId group) async =>
      projectJournal(group, await ledger.readOps(group));

  GroupProjection projectJournal(GroupId group, List<StoredLedgerOp> rows) {
    final cached = _projections[group];
    if (cached != null && cached.$1.length == rows.length) {
      var i = 0;
      while (i < rows.length && identical(cached.$1[i], rows[i].op)) {
        i++;
      }
      if (i == rows.length) return cached.$2;
    }
    // Compare the complete journal, including buffered operations. Openings
    // are not projector input, and are read independently for display.
    final ops = rows.map((row) => row.op).toList();
    final result = GroupProjector.project(ops);
    _projections[group] = (ops, result);
    return result;
  }

  Future<T> _serial<T>(Future<T> Function() action) {
    if (_closing) return Future.error(StateError('Closed group workspace'));
    final result = _tail.then((_) async {
      await _ensureShareStartup();
      return action();
    });
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<T> _groupWrite<T>(GroupId group, Future<T> Function() action) =>
      _serial(() {
        _requireWritable(group);
        return action();
      });

  String _entry(GroupId group, String key) =>
      'workspace.v1/${group.toHex()}/$key';

  Future<Object?> _read(GroupId group, String key) async {
    final bytes = await secrets.read(_entry(group, key));
    return bytes == null ? null : jsonDecode(utf8.decode(bytes));
  }

  Future<void> _write(GroupId group, String key, Object value) =>
      secrets.write(_entry(group, key), utf8.encode(jsonEncode(value)));

  Future<GroupId> seedLisbon() => _serial(() async {
    if (!demo || ledger is! MemoryLedgerStore || secrets.isPersistent) {
      throw StateError('The Lisbon fixture requires an isolated demo');
    }
    final ops = LisbonDemoFixture.load();
    final group = LisbonDemoFixture.groupId;
    if (await ledger.readLocalGroup(group) != null) return group;
    final genesis = ops.first;
    final created = genesis.payload as GroupCreated;
    final names = ['Camille', 'Jules', 'Nadia', 'Theo'];
    final charter = [
      for (final (index, member) in created.members.indexed)
        MemberCharterEntry(
          id: member.id,
          localDisplayName: names[index],
          defaultWeight: member.defaultWeight,
        ),
    ];
    for (final (index, member) in created.members.indexed) {
      // The synthetic scalars are public and never used for real groups.
      final scalar = Uint8List(32)..[31] = index + 1;
      try {
        await secrets.write(_entry(group, 'author/${member.id.value}'), scalar);
        _authorPublicKeys[(group, member.id)] = (
          Bytes32.sha256(scalar),
          member.authorXOnlyPubkeyHex!,
        );
      } finally {
        scalar.fillRange(0, scalar.length, 0);
      }
    }
    await _write(group, 'me', charter.first.id.value);
    final invite = GroupInvite(
      groupSecret32: keys.generateGroupSecret(),
      groupTitle: 'Séjour Lisbonne',
      members: charter,
      genesis: genesis,
      relays: const [],
    );
    await invite.join(ledger, keys);
    await ledger.merge([
      for (final (index, op) in ops.indexed.skip(1))
        LedgerOpEntry(
          op,
          openings: {
            if (LisbonDemoFixture.expenseLabel(index) case final label?)
              CommitmentFieldId.label: FieldOpening(
                fieldId: CommitmentFieldId.label,
                salt32: Uint8List(32)..[31] = index,
                value: label,
              ),
          },
        ),
    ]);
    _changes.add(group);
    return group;
  });

  Future<GroupId> create({
    required String title,
    required List<({String name, int weight})> members,
    required Currency currency,
    required AccountingPolicy policy,
    bool bindAllMembers = false,
    bool reserveSlots = false,
    bool startInSats = false,
    Future<void> Function()? yieldToUi,
  }) => _serial(() async {
    if (title.trim().isEmpty ||
        members.isEmpty ||
        members.any((member) => member.name.trim().isEmpty)) {
      throw const FormatException('Missing group title or member');
    }
    final charter = [
      for (final (index, member) in members.indexed)
        MemberCharterEntry(
          id: MemberId('m$index'),
          localDisplayName: member.name.trim(),
          defaultWeight: member.weight,
        ),
    ];
    final authors = <MemberId, ({Uint8List secret, String publicKey})>{};
    final claims = <MemberId, ({Uint8List secret, String publicKey})>{};
    try {
      for (final member in bindAllMembers ? charter : charter.take(1)) {
        if (yieldToUi != null) await yieldToUi();
        authors[member.id] = await runLedgerWork(_newSigningIdentity);
      }
      for (final member in charter.skip(1)) {
        if (bindAllMembers || !reserveSlots) break;
        if (yieldToUi != null) await yieldToUi();
        claims[member.id] = await runLedgerWork(_newSigningIdentity);
      }
      if (yieldToUi != null) await yieldToUi();
      final author = authors[charter.first.id]!;
      final hlc = CoarseHlc(nowMinute, 0);
      final genesis = await signLedgerOp(
        hlc: hlc,
        secretKey32: author.secret,
        payload: GroupCreated(
          genesisNonce16: encodeLowerHex(randomBytes(16)),
          accountingPolicy: policy,
          defaultFiatCurrency: currency,
          members: [
            for (final member in charter)
              LedgerMemberSpec(
                id: member.id,
                defaultWeight: member.defaultWeight,
                authorXOnlyPubkeyHex: authors[member.id]?.publicKey,
                claimXOnlyPubkeyHex: claims[member.id]?.publicKey,
              ),
          ],
          hlc: hlc,
        ),
      );
      final invite = GroupInvite(
        groupSecret32: randomBytes(32),
        groupTitle: title.trim(),
        members: charter,
        genesis: genesis,
        relays: defaultRelays,
      );
      for (final item in authors.entries) {
        await secrets.write(
          _entry(invite.groupId, 'author/${item.key.value}'),
          item.value.secret,
        );
        _authorPublicKeys[(invite.groupId, item.key)] = (
          Bytes32.sha256(item.value.secret),
          item.value.publicKey,
        );
      }
      for (final item in claims.entries) {
        await secrets.write(
          _entry(invite.groupId, 'slotClaim/${item.key.value}'),
          item.value.secret,
        );
      }
      await _write(invite.groupId, 'me', charter.first.id.value);
      if (startInSats) await _write(invite.groupId, 'startInSats', true);
      await secrets.flush();
      for (final item in authors.entries) {
        await _requireStoredSecret(
          _entry(invite.groupId, 'author/${item.key.value}'),
          item.value.secret,
        );
      }
      for (final item in claims.entries) {
        await _requireStoredSecret(
          _entry(invite.groupId, 'slotClaim/${item.key.value}'),
          item.value.secret,
        );
      }
      await _prepareLocalWrites(invite.groupId);
      await _recordLocalWrite(genesis);
      await invite.join(
        ledger,
        keys,
        beforeCommit: () => _persistInitialRelays(invite),
      );
      _localWriteChanged(invite.groupId);
      return invite.groupId;
    } finally {
      for (final identity in [...authors.values, ...claims.values]) {
        identity.secret.fillRange(0, identity.secret.length, 0);
      }
    }
  });

  Future<GroupId> join(String fragment) async {
    final value = _fragment(fragment);
    final invite = await runLedgerWork(() => InviteFragmentCodec.decode(value));
    return _join(invite);
  }

  Future<GroupId> _join(GroupInvite invite) async {
    final group = invite.groupId;
    if (!demo && group == LisbonDemoFixture.groupId) {
      throw const FormatException('The Lisbon fixture is demo-only');
    }
    final target = invite.targetMemberId;
    final claimSecret = invite.takeSlotClaimSecret32();
    try {
      await _groupWrite(group, () async {
        final existing = await ledger.readLocalGroup(group);
        await invite.join(
          ledger,
          keys,
          beforeCommit: () async {
            await _prepareLocalWrites(
              group,
              degradeOnFailure: existing != null,
            );
            await _persistInitialRelays(invite, rejoining: existing != null);
          },
        );
        _changes.add(group);
      });
      if (target != null && claimSecret != null) {
        if (invite.relays.isNotEmpty) await synchronizeForClaim(group);
        await _groupWrite(
          group,
          () => _claim(group, target, claimSecret: claimSecret),
        );
      }
      scheduleSync(group);
      return group;
    } finally {
      claimSecret?.fillRange(0, claimSecret.length, 0);
    }
  }

  Future<void> _persistInitialRelays(
    GroupInvite invite, {
    bool rejoining = false,
  }) async {
    final key = _entry(invite.groupId, 'relays');
    // Only a committed group owns its relay list. A failed first join may
    // have left different bytes here without passing the durability check.
    final saved = rejoining ? await secrets.read(key) : null;
    final expected =
        saved ??
        utf8.encode(
          jsonEncode(invite.relays.map((uri) => uri.toString()).toList()),
        );
    if (saved == null) await secrets.write(key, expected);
    await secrets.flush();
    await _requireStoredSecret(key, expected);
  }

  Future<void> claim(GroupId group, MemberId member) =>
      _groupWrite(group, () => _claim(group, member));

  Future<void> _claim(
    GroupId group,
    MemberId member, {
    Uint8List? claimSecret,
  }) async {
    final projection = await project(group);
    final spec = projection.members[member];
    if (spec == null) throw const FormatException('Unknown member');
    final current = await boundMember(group, projection);
    if (current == member || (current != null && claimSecret != null)) return;
    if (current != null) {
      throw const FormatException('This device already has a place');
    }
    final publicKey = await memberPublicKey(group, member);
    // A targeted invitation must not replace this device's existing identity
    // in the group, or reclaim a place already rotated on another device.
    var rotate = false;
    if (claimSecret != null) {
      if (spec.authorXOnlyPubkeyHex != publicKey) {
        final claimKey = await _publicKey(claimSecret);
        if (spec.claimXOnlyPubkeyHex != claimKey) return;
        rotate = true;
      }
    }
    if (spec.claimXOnlyPubkeyHex != null && !rotate) {
      throw const FormatException('This seat needs its own invitation');
    }
    // The binding must not outlive the device key it refers to.
    await secrets.flush();
    await _requireStoredSigningKey(
      _entry(group, 'author/${member.value}'),
      publicKey,
      pairEntry: 'author.v1/${group.toHex()}/${member.value}',
    );
    var changed = false;
    try {
      if (spec.authorXOnlyPubkeyHex == null || rotate) {
        await _append(
          group,
          MemberUpserted(
            member: LedgerMemberSpec(
              id: member,
              authorXOnlyPubkeyHex: publicKey,
              defaultWeight: spec.defaultWeight,
            ),
          ),
          member: member,
          projection: projection,
          signingKey: claimSecret,
          notify: false,
        );
        changed = true;
        if (rotate) {
          await discardClaimKeys(group, await project(group));
        }
      } else if (spec.authorXOnlyPubkeyHex != publicKey) {
        throw const FormatException('This slot already has a signing key');
      }
      final completedPending = await pendingMember(group) != null;
      await _write(group, 'me', member.value);
      changed = true;
      if (completedPending) {
        await _write(group, 'pendingSlot', const <String, Object?>{});
      }
    } finally {
      if (changed) _localWriteChanged(group);
    }
  }

  void _localWriteChanged(GroupId group) {
    _changes.add(group);
    scheduleSync(group);
  }

  Future<MemberId?> currentMember(GroupId group) async =>
      switch (await _read(group, 'me')) {
        final String id => MemberId(id),
        _ => null,
      };

  Future<bool> startsInSats(GroupId group) async =>
      await _read(group, 'startInSats') == true;

  Future<MemberId?> boundMember(
    GroupId group,
    GroupProjection projection,
  ) async {
    final member = await currentMember(group);
    final binding = projection.members[member]?.authorXOnlyPubkeyHex;
    if (member == null || binding == null) return null;
    return await memberPublicKey(group, member) == binding ? member : null;
  }

  Future<({MemberId member, String? name, bool unconfirmed})?> _pendingSlot(
    GroupId group,
  ) async {
    if (await currentMember(group) != null &&
        await boundMember(group, await project(group)) != null) {
      return null;
    }
    try {
      final current = await _read(group, 'pendingSlot');
      if (current != null) {
        return switch (current) {
          {
            'member': final String id,
            'name': final String? name,
            'unconfirmed': final bool unconfirmed,
          } =>
            (member: MemberId(id), name: name, unconfirmed: unconfirmed),
          _ => null,
        };
      }
      final legacy = await _read(group, 'pendingMember');
      final name = await _read(group, 'pendingDisplayName');
      return legacy is String
          ? (
              member: MemberId(legacy),
              name: name is String ? name : null,
              unconfirmed: false,
            )
          : null;
    } on FormatException {
      return null;
    }
  }

  Future<MemberId?> pendingMember(GroupId group) async =>
      (await _pendingSlot(group))?.member;

  Future<({MemberId member, String name, String text, bool unconfirmed})?>
  pendingNamedSlot(GroupId group) async {
    final pending = await _pendingSlot(group);
    final name = pending?.name;
    if (pending == null ||
        name == null ||
        !FieldOpening.isAllowedValue(name) ||
        name.trim().isEmpty) {
      return null;
    }
    final member = pending.member;
    final key = await memberPublicKey(group, member);
    if (await _pendingSlot(group) != pending) return null;
    return (
      member: member,
      name: name,
      text: '${member.value} $key $name',
      unconfirmed: pending.unconfirmed,
    );
  }

  Future<void> setNamedSlotHandoff(
    GroupId group,
    String request, {
    required bool unconfirmed,
  }) => _groupWrite(group, () async {
    final pending = await pendingNamedSlot(group);
    if (pending == null || pending.text != request) {
      throw StateError('The local join request changed');
    }
    await _savePendingSlot(group, pending.member, pending.name, unconfirmed);
  });

  Future<void> _savePendingSlot(
    GroupId group,
    MemberId member,
    String? name,
    bool unconfirmed,
  ) async {
    await _write(group, 'pendingSlot', {
      'member': member.value,
      'name': name,
      'unconfirmed': unconfirmed,
    });
    await secrets.flush();
  }

  Future<String> requestNewSlot(GroupId group, MemberId requested) =>
      _groupWrite(group, () async {
        final projection = await project(group);
        if (projection.members.containsKey(requested)) {
          throw const FormatException('The requested member already exists');
        }
        final key = await memberPublicKey(group, requested);
        await _savePendingSlot(group, requested, null, false);
        return '${requested.value} $key';
      });

  Future<void> _requireStoredSecret(String entry, Uint8List expected) async {
    final stored = await secrets.read(entry);
    if (stored == null) throw StateError('Missing durable secret');
    try {
      if (stored.length == expected.length) {
        var different = 0;
        for (var i = 0; i < expected.length; i++) {
          different |= stored[i] ^ expected[i];
        }
        if (different == 0) return;
      }
      throw StateError('Durable secret differs from prepared value');
    } finally {
      stored.fillRange(0, stored.length, 0);
    }
  }

  Future<void> _requireStoredSigningKey(
    String entry,
    String? expected, {
    String? pairEntry,
  }) async {
    final current = await secrets.read(entry);
    final stored =
        current ?? (pairEntry == null ? null : await secrets.read(pairEntry));
    if (stored == null) throw StateError('Missing durable signing key');
    try {
      final scalar = current == null && stored.length == 64
          ? Uint8List.sublistView(stored, 0, 32)
          : stored;
      if (expected == null ||
          (current == null &&
              (stored.length != 64 ||
                  encodeLowerHex(Uint8List.sublistView(stored, 32)) !=
                      expected)) ||
          await _publicKey(scalar) != expected) {
        throw StateError('Durable signing key does not match public key');
      }
    } finally {
      stored.fillRange(0, stored.length, 0);
    }
  }

  Future<Uint8List> _author(GroupId group, MemberId member) async {
    final entry = _entry(group, 'author/${member.value}');
    final existing = await secrets.read(entry);
    if (existing != null) return existing;
    // Preserve installations that used the key manager's original entry.
    final pairEntry = 'author.v1/${group.toHex()}/${member.value}';
    final legacy = await secrets.read(pairEntry);
    if (legacy != null) {
      try {
        if (legacy.length != 64) throw StateError('Invalid legacy keypair');
        final scalar = Uint8List.sublistView(legacy, 0, 32);
        final publicKey = encodeLowerHex(Uint8List.sublistView(legacy, 32));
        final fingerprint = Bytes32.sha256(scalar);
        if (_authorPublicKeys[(group, member)] != (fingerprint, publicKey) &&
            await _publicKey(scalar) != publicKey) {
          throw StateError('Invalid legacy keypair');
        }
        _authorPublicKeys[(group, member)] = (fingerprint, publicKey);
        return Uint8List.fromList(scalar);
      } finally {
        legacy.fillRange(0, legacy.length, 0);
      }
    }
    final fresh = await runLedgerWork(_newSigningIdentity);
    final pair = Uint8List(64)
      ..setRange(0, 32, fresh.secret)
      ..setRange(32, 64, decodeLowerHex(fresh.publicKey, length: 32));
    try {
      if (await secrets.writeIfAbsent(pairEntry, pair)) {
        _authorPublicKeys[(group, member)] = (
          Bytes32.sha256(fresh.secret),
          fresh.publicKey,
        );
        return Uint8List.fromList(fresh.secret);
      }
      return await _author(group, member);
    } finally {
      pair.fillRange(0, pair.length, 0);
      fresh.secret.fillRange(0, fresh.secret.length, 0);
    }
  }

  Future<String?> authorPublicKey(GroupId group) async {
    final member = await currentMember(group);
    if (member == null) return null;
    return memberPublicKey(group, member);
  }

  Future<String> memberPublicKey(GroupId group, MemberId member) async {
    final private = await _author(group, member);
    try {
      final id = (group, member);
      final fingerprint = Bytes32.sha256(private);
      if (_authorPublicKeys[id] case (final saved, final publicKey)
          when saved == fingerprint) {
        return publicKey;
      }
      final publicKey = await _publicKey(private);
      _authorPublicKeys[id] = (fingerprint, publicKey);
      return publicKey;
    } finally {
      private.fillRange(0, private.length, 0);
    }
  }

  Future<MemberId> addOpenMember(GroupId group, String displayName) =>
      _groupWrite(group, () async {
        final projection = await project(group);
        final actor = await boundMember(group, projection);
        if (actor == null) throw StateError('Select a member first');
        final id = _unusedMember(projection);
        await _writeAlias(
          group,
          projection,
          actor,
          LedgerMemberSpec(id: id),
          displayName,
        );
        return id;
      });

  Future<String> requestNamedSlot(GroupId group, String displayName) =>
      _groupWrite(group, () async {
        final name = displayName.trim();
        if (name.isEmpty || !FieldOpening.isAllowedValue(name)) {
          throw const FormatException('Invalid member name');
        }
        final id = _unusedMember(await project(group));
        final key = await memberPublicKey(group, id);
        await _savePendingSlot(group, id, name, false);
        return '${id.value} $key $name';
      });

  MemberId _unusedMember(GroupProjection projection) {
    final usedHues = {
      for (final member in projection.members.keys) member.hueSlot,
    };
    final usedPairs = {
      for (final member in projection.members.keys)
        (member.hueSlot, member.patternSlot),
    };
    int? residue;
    for (var i = 0; i < 64; i++) {
      final candidate = MemberId('m$i');
      if (usedPairs.contains((candidate.hueSlot, candidate.patternSlot))) {
        continue;
      }
      residue ??= i;
      if (!usedHues.contains(candidate.hueSlot)) {
        residue = i;
        break;
      }
    }
    final modulus = BigInt.from(64);
    MemberId id;
    do {
      final random = BigInt.parse(encodeLowerHex(randomBytes(16)), radix: 16);
      final index = residue == null
          ? random
          : random - (random % modulus) + BigInt.from(residue);
      id = MemberId('m$index');
    } while (projection.members.containsKey(id));
    return id;
  }

  Future<void> renameMember(
    GroupId group,
    MemberId member,
    String newDisplayName,
  ) => _groupWrite(group, () async {
    final projection = await project(group);
    final actor = await boundMember(group, projection);
    final spec = projection.members[member];
    if (actor == null || spec == null) throw StateError('Unknown member');
    await _writeAlias(group, projection, actor, spec, newDisplayName);
  });

  Future<void> _writeAlias(
    GroupId group,
    GroupProjection projection,
    MemberId actor,
    LedgerMemberSpec spec,
    String displayName,
  ) async {
    final name = displayName.trim();
    if (name.isEmpty) throw const FormatException('Empty member name');
    final opening = FieldOpening.fresh(
      fieldId: CommitmentFieldId.memberAlias,
      value: name,
    );
    await _append(
      group,
      MemberUpserted(
        member: spec,
        aliasCommitmentHex: await CommitmentManager.computeCommitmentHex(
          opening,
        ),
      ),
      member: actor,
      projection: projection,
      openings: {CommitmentFieldId.memberAlias: opening},
    );
  }

  /// Only the current key of the charter creator can authorize a new slot.
  Future<void> authorizeMember(
    GroupId group,
    MemberId member,
    String publicKey, {
    String? displayName,
  }) => _groupWrite(group, () async {
    decodeLowerHex(publicKey, length: 32);
    final projection = await project(group);
    final genesis = projection.genesis;
    final memberId = await currentMember(group);
    final creator = genesis == null
        ? null
        : (genesis.payload as GroupCreated).members
              .where(
                (spec) =>
                    spec.authorXOnlyPubkeyHex == genesis.authorXOnlyPubkeyHex,
              )
              .singleOrNull;
    if (creator == null || memberId != creator.id) {
      throw StateError('Only the charter author can authorize another member');
    }
    if (projection.members.containsKey(member)) {
      throw StateError('An existing slot must claim its own key');
    }
    if (projection.members.values.any(
      (spec) => spec.authorXOnlyPubkeyHex == publicKey,
    )) {
      throw StateError('This signing key is already bound');
    }
    if (displayName != null) {
      await _writeAlias(
        group,
        projection,
        creator.id,
        LedgerMemberSpec(id: member, authorXOnlyPubkeyHex: publicKey),
        displayName,
      );
      return;
    }
    await _append(
      group,
      MemberUpserted(
        member: LedgerMemberSpec(id: member, authorXOnlyPubkeyHex: publicKey),
      ),
      member: creator.id,
      projection: projection,
    );
  });

  Future<SignedLedgerOp> append(
    GroupId group,
    LedgerOpPayload payload, {
    Map<CommitmentFieldId, FieldOpening> openings = const {},
    MemberId? demoAuthor,
    GroupProjection? expenseFrontier,
    CoarseHlc? expenseClock,
    SettlementExpectation? settlementExpectation,
  }) => _groupWrite(group, () async {
    final projection = await project(group);
    final member = demoAuthor ?? await currentMember(group);
    if (member == null) throw StateError('Select a member before writing');
    if (payload is ExpenseUpdated) _checkExpenseEdit(projection, payload);
    if (expenseFrontier != null && !identical(expenseFrontier, projection)) {
      throw const ExpenseFrontierChanged();
    }
    return _append(
      group,
      payload,
      member: member,
      projection: projection,
      openings: openings,
      clockOverride: expenseClock,
      settlementExpectation: settlementExpectation,
    );
  });

  Future<void> applySettlementAction(
    GroupId group,
    ProjectedSettlement target,
    SettlementAction action, {
    MemberId? expectedActor,
  }) => _groupWrite(group, () async {
    final projection = await project(group);
    final actor = await boundMember(group, projection);
    if (actor == null || (expectedActor != null && actor != expectedActor)) {
      throw const SettlementRequestChanged();
    }
    final expected = _SettlementActionExpectation(target, actor, action);
    final author = projection.members[actor]!.authorXOnlyPubkeyHex!;
    expected.validate(projection, author);
    await _append(
      group,
      expected.payload,
      member: actor,
      projection: projection,
      settlementAction: expected,
    );
  });

  void _checkExpenseEdit(GroupProjection latest, ExpenseUpdated edit) {
    final expense = latest.expenses
        .where((item) => item.rootOpId == edit.targetExpenseOpId)
        .firstOrNull;
    if (expense?.effectiveOpId != edit.replacesOpId ||
        !latest.members.containsKey(edit.payerId) ||
        edit.participants.any(
          (share) => !latest.members.containsKey(share.memberId),
        )) {
      throw const StaleExpenseEdit();
    }
  }

  Future<SignedLedgerOp> _append(
    GroupId group,
    LedgerOpPayload payload, {
    required MemberId member,
    required GroupProjection projection,
    Map<CommitmentFieldId, FieldOpening> openings = const {},
    Uint8List? signingKey,
    CoarseHlc? clockOverride,
    SettlementExpectation? settlementExpectation,
    _SettlementActionExpectation? settlementAction,
    bool notify = true,
  }) async {
    final key = signingKey ?? await _author(group, member);
    try {
      if (settlementExpectation != null) {
        if (payload is SettlementRequested) {
          pendingRepayment.guardRequest(group, settlementExpectation.transfer);
        }
        final latest = await project(group);
        checkSettlement(latest, settlementExpectation);
        // New causal parents may have arrived during key lookup.
        projection = latest;
      }
      final op = await signLedgerOp(
        groupId: group,
        causalParents: projection.appliedTips,
        hlc: clockOverride ?? nextClock(projection),
        secretKey32: key,
        payload: payload,
      );
      final spec = projection.members[member];
      final firstClaim = switch (payload) {
        MemberUpserted(member: final claim) =>
          spec != null &&
              spec.authorXOnlyPubkeyHex == null &&
              claim.id == member &&
              claim.authorXOnlyPubkeyHex != null &&
              (spec.claimXOnlyPubkeyHex == null
                  ? claim.authorXOnlyPubkeyHex == op.authorXOnlyPubkeyHex
                  : spec.claimXOnlyPubkeyHex == op.authorXOnlyPubkeyHex &&
                        claim.authorXOnlyPubkeyHex != op.authorXOnlyPubkeyHex),
        _ => false,
      };
      if (!firstClaim &&
          spec?.authorXOnlyPubkeyHex != op.authorXOnlyPubkeyHex) {
        throw StateError('Select a member bound to this signing key');
      }
      if (payload is ExpenseUpdated) {
        _checkExpenseEdit(await project(group), payload);
      } else if (settlementExpectation != null) {
        checkSettlement(await project(group), settlementExpectation);
      }
      if (payload is SettlementRequested && settlementExpectation != null) {
        pendingRepayment.guardRequest(group, settlementExpectation.transfer);
      }
      await _recordLocalWrite(op);
      await ledger.append(
        op,
        openings: openings,
        validate:
            settlementExpectation == null &&
                settlementAction == null &&
                payload is! ExpenseUpdated
            ? null
            : (current) {
                // Run under the same writer lock/transaction as the insertion.
                // A relay merge can finish after signing or origin reservation.
                final latest = GroupProjector.project(current);
                settlementAction?.validate(latest, op.authorXOnlyPubkeyHex);
                if (payload is ExpenseUpdated) {
                  _checkExpenseEdit(latest, payload);
                  if (latest.members[member]?.authorXOnlyPubkeyHex !=
                      op.authorXOnlyPubkeyHex) {
                    throw const StaleExpenseEdit();
                  }
                }
                if (settlementExpectation == null) {
                  return LedgerAppendDecision.allow;
                }
                checkSettlement(latest, settlementExpectation);
                if (latest.members[member]?.authorXOnlyPubkeyHex !=
                    op.authorXOnlyPubkeyHex) {
                  throw const SettlementRequestChanged();
                }
                if (payload is SettlementRequested) {
                  pendingRepayment.guardRequest(
                    group,
                    settlementExpectation.transfer,
                  );
                }
                return LedgerAppendDecision.allow;
              },
      );
      if (notify) _localWriteChanged(group);
      return op;
    } finally {
      key.fillRange(0, key.length, 0);
    }
  }

  CoarseHlc nextClock(GroupProjection projection) {
    final now = nowMinute;
    final local = CoarseHlc(now, 0);
    final remote = projection.maxAppliedClock;
    return (remote != null && remote.compareTo(local) > 0 ? remote : local)
        .tick(now);
  }

  Map<MemberId, String> _charterNames(LocalLedgerGroup local) {
    final data = jsonDecode(local.charterJson);
    return {
      if (data case {'members': final List<Object?> members})
        for (final member in members)
          if (member case [final String id, int _, final String name])
            MemberId(id): name,
    };
  }

  Future<Map<MemberId, String>> names(
    GroupId group, {
    LocalLedgerGroup? local,
    List<StoredLedgerOp>? rows,
    GroupProjection? projection,
  }) async {
    local ??= await ledger.readLocalGroup(group);
    if (local == null) return {};
    rows ??= await ledger.readOps(group);
    projection ??= projectJournal(group, rows);
    final aliases = {
      for (final row in rows)
        row.op.opId: row.openings[CommitmentFieldId.memberAlias]?.value,
    };
    return {
      ..._charterNames(local),
      for (final entry in projection.aliasSourceOpByMember.entries)
        entry.key: ?aliases[entry.value],
    };
  }

  Future<List<Uri>> relays(GroupId group) async =>
      switch (await _read(group, 'relays')) {
        final List<Object?> data => [
          for (final item in data.whereType<String>()) Uri.parse(item),
        ],
        _ => [],
      };

  /// Whether this device has local writes not yet accepted by a relay. This
  /// says nothing about peer receipt or whether the group is fully synced.
  /// Legacy or restored rows without complete publication proof are unknown.
  /// Listen to [changes] for invalidation.
  Future<GroupShareState> shareState(GroupId group) async {
    if (temporary) return GroupShareState.temporarySession;
    if (_degradedGroups.contains(group)) return GroupShareState.unknown;
    if ((await relays(group)).isEmpty) {
      return GroupShareState.noRelayConfigured;
    }
    await _ensureShareStartup();
    if (_degradedGroups.contains(group)) return GroupShareState.unknown;
    final progress = await syncStore.readLocalShareProgress(
      ledger.instanceUuid,
      group,
    );
    if (progress.pending.isNotEmpty &&
        (await ledger.readOps(group))
            .any((row) => progress.pending.contains(row.op.opId.toHex()))) {
      return GroupShareState.unsharedLocalWrites;
    }
    return progress.coverageKnown
        ? GroupShareState.noUnsharedLocalWrites
        : GroupShareState.unknown;
  }

  Future<void> _ensureShareStartup() =>
      _shareStartup ??= _prepareExistingGroups();

  Future<void> _prepareExistingGroups() async {
    try {
      if (!demo && !temporary) {
        // Interrupted creation can leave a reservation and relay settings,
        // but neither a listed group nor its genesis.
        for (final group in await ledger.listGroups()) {
          try {
            await _prepareLocalWrites(group.groupId);
          } on Object {
            // The failed group is marked by the origin preparation guard.
          }
          _activeTimes[group.groupId] ??= await _activeTime(group);
        }
      }
      _sharePrepared = true;
    } on Object {
      _shareStartup = null;
      rethrow;
    }
  }

  Future<void> _prepareLocalWrites(
    GroupId group, {
    bool degradeOnFailure = true,
  }) async {
    if (temporary || demo) return;
    try {
      await syncStore.prepareLocalWrites(
        ledger.instanceUuid,
        group,
        () async => {
          for (final row in await ledger.readOps(group)) row.op.opId.toHex(),
        },
      );
    } on Object {
      if (degradeOnFailure) _markDegraded(group);
      rethrow;
    }
  }

  Future<void> _recordLocalWrite(SignedLedgerOp op) async {
    _requireWritable(op.groupId);
    if (!temporary && !demo) {
      // Do not commit without a durable origin reservation: an in-memory
      // fallback to unknown would be lost on restart with a known marker.
      try {
        await syncStore.recordLocalWrite(ledger.instanceUuid, op);
      } on Object {
        _markDegraded(op.groupId);
        rethrow;
      }
    }
  }

  Future<void> configureRelays(GroupId group, List<Uri> urls) =>
      _groupWrite(group, () async {
        final normalized = urls.toSet();
        if (normalized.length > 8 ||
            normalized.any(
              (url) =>
                  url.scheme != 'wss' ||
                  url.host.isEmpty ||
                  url.userInfo.isNotEmpty ||
                  url.hasFragment ||
                  url.toString().length > 256,
            )) {
          throw const FormatException('Invalid relay list');
        }
        await _closeEngine(group);
        await _write(
          group,
          'relays',
          normalized.map((url) => url.toString()).toList(),
        );
        _changes.add(group);
        scheduleSync(group);
      });

  Future<GroupSyncEngine> _engine(GroupId group) async {
    if (_channels[group] case final current?) return current.$1;
    final secret = await keys.loadGroupSecret(group);
    if (secret == null) throw StateError('Missing group capability');
    try {
      final connections = (await relays(group)).map(openRelay).toList();
      final engine = GroupSyncEngine(
        groupId: group,
        groupSecret32: secret,
        ledger: RepositorySyncLedger(ledger),
        store: syncStore,
        secretsStore: secrets,
        relays: connections,
        nowSec: () => clock().millisecondsSinceEpoch ~/ 1000,
      );
      _channels[group] = (engine, connections);
      return engine;
    } finally {
      secret.fillRange(0, secret.length, 0);
    }
  }

  Future<PublishResult> synchronize(GroupId group, {bool force = false}) =>
      _synchronize(group, force: force);

  Future<PublishResult> _synchronize(
    GroupId group, {
    bool force = false,
    bool publishOnly = false,
    bool Function()? mayStart,
  }) {
    if (_closing) return Future.error(StateError('Closed group workspace'));
    if (_degradedGroups.contains(group) || mayStart?.call() == false) {
      return Future.value(PublishResult.deferred);
    }
    if (_syncing[group] case final publication?
        when !publishOnly && _publishingOnly.contains(group)) {
      // A push did not poll. Continue with discovery after it; concurrent
      // callers still share the next poll and recheck visibility before I/O.
      return publication
          .then<void>((_) {}, onError: (Object _, StackTrace _) {})
          .then((_) => _synchronize(group, force: force, mayStart: mayStart));
    }
    return _syncing.putIfAbsent(group, () async {
      if (publishOnly) _publishingOnly.add(group);
      int? startedGen;
      PublishResult? result;
      try {
        if (!_sharePrepared) await _ensureShareStartup();
        if (_degradedGroups.contains(group)) return PublishResult.deferred;
        if (publishGroup case final publish? when publishOnly) {
          startedGen = _writeGen[group] ?? 0;
          result = await publish(group);
          return result;
        }
        if (synchronizeGroup case final override?) {
          startedGen = _writeGen[group] ?? 0;
          result = await Future<PublishResult>.sync(
            () => override(group, force: force),
          );
          return result;
        }
        // Serialize engine setup, not the relay I/O. An offline sync must not
        // keep local projection and claim writes behind it.
        final engine = await _groupWrite(group, () => _engine(group));
        if (mayStart?.call() == false) return PublishResult.deferred;
        startedGen = _writeGen[group] ?? 0;
        result = publishOnly
            ? await engine.publishPending()
            : await engine.synchronize(force: force);
        return result;
      } finally {
        try {
          if (!publishOnly && startedGen != null && !_closing) {
            await discardClaimKeys(group, await project(group));
          }
        } finally {
          _publishingOnly.remove(group);
          _syncing.remove(group);
          if (!_closing) {
            final published =
                result == PublishResult.unchanged ||
                result == PublishResult.advertised;
            if (published && startedGen != null) {
              _syncedGen[group] = startedGen;
            }
            if ((_syncedGen[group] ?? 0) < (_writeGen[group] ?? 0)) {
              final cooldown =
                  _channels[group]?.$1.pendingPublishDelay ?? Duration.zero;
              _ensureSyncTimer(
                group,
                published
                    ? syncDebounce
                    : result == PublishResult.deferred &&
                          cooldown > Duration.zero
                    ? cooldown
                    : deferredSyncRetry,
              );
            }
            // The pull may have merged a claim even if the publish failed.
            if (startedGen != null) _changes.add(group);
          }
        }
      }
    });
  }

  Future<PublishResult?> refreshRetention(GroupId group) async {
    if (_closing || demo) return null;
    if ((await relays(group)).isEmpty) return null;
    if (await isGroupDegraded(group)) return null;
    final engine = await _groupWrite(group, () => _engine(group));
    return engine.refreshRetention();
  }

  Future<void> synchronizeForClaim(GroupId group) async {
    try {
      await synchronize(group).timeout(const Duration(seconds: 3));
    } on Object {
      // Claiming remains possible offline; refresh will reconcile after sync.
    }
  }

  Future<DurabilityState> durability(GroupId group) async {
    if (temporary) return DurabilityState.temporaryBrowserSession;
    if (_closing || _syncing.containsKey(group)) {
      return secrets.durability;
    }
    return _serial(() async {
      if (_syncing.containsKey(group) || _degradedGroups.contains(group)) {
        return secrets.durability;
      }
      return (await _engine(group)).durability();
    });
  }

  Future<List<MemberId>> inviteTargets(GroupId group) async {
    final projection = await project(group);
    await discardClaimKeys(group, projection);
    return [
      for (final member in projection.members.values)
        if (member.claimXOnlyPubkeyHex != null)
          if (await _hasSlotClaim(group, member.id)) member.id,
    ];
  }

  Future<void> discardClaimKeys(
    GroupId group,
    GroupProjection projection,
  ) async {
    final created = projection.genesis?.payload as GroupCreated?;
    if (created == null) return;
    final pruned = _prunedReservations.putIfAbsent(group, () => {});
    for (final initial in created.members) {
      final slot = initial.id;
      if (pruned.contains(slot) ||
          projection.members[slot]?.authorXOnlyPubkeyHex == null) {
        continue;
      }
      try {
        await secrets.delete(_entry(group, 'slotClaim/${slot.value}'));
        pruned.add(slot);
      } on Object {
        // Retry on the next projection; invite issuance also checks the
        // projected binding, regardless of whether deletion succeeded.
      }
    }
  }

  Future<bool> _hasSlotClaim(GroupId group, MemberId member) async {
    final key = await secrets.read(_entry(group, 'slotClaim/${member.value}'));
    if (key == null) return false;
    key.fillRange(0, key.length, 0);
    return true;
  }

  Future<Uri> inviteLink(GroupId group, {MemberId? targetMemberId}) async {
    final projection = await project(group);
    await discardClaimKeys(group, projection);
    final genesis = projection.genesis!;
    final local = await ledger.readLocalGroup(group);
    final charterDisplay = _charterNames(local!);
    final relayHints = await relays(group);
    final secret = await keys.loadGroupSecret(group);
    if (secret == null) throw StateError('Missing group capability');
    Uint8List? slotClaim;
    try {
      if (targetMemberId != null) {
        slotClaim = await secrets.read(
          _entry(group, 'slotClaim/${targetMemberId.value}'),
        );
        final current = await project(group);
        if (slotClaim == null ||
            current.members[targetMemberId]?.claimXOnlyPubkeyHex !=
                await _publicKey(slotClaim)) {
          throw StateError('No unclaimed reservation for this member');
        }
      }
      final invite = GroupInvite(
        groupSecret32: secret,
        groupTitle: local.localTitle,
        members: [
          for (final member in (genesis.payload as GroupCreated).members)
            MemberCharterEntry(
              id: member.id,
              localDisplayName: charterDisplay[member.id] ?? member.id.value,
              defaultWeight: member.defaultWeight,
            ),
        ],
        genesis: genesis,
        relays: relayHints,
        targetMemberId: targetMemberId,
        slotClaimSecret32: slotClaim,
      );
      try {
        return inviteBase.replace(
          fragment: InviteFragmentCodec.encode(invite).substring(1),
        );
      } finally {
        final copy = invite.takeSlotClaimSecret32();
        copy?.fillRange(0, copy.length, 0);
      }
    } finally {
      secret.fillRange(0, secret.length, 0);
      slotClaim?.fillRange(0, slotClaim.length, 0);
    }
  }

  Future<void> storePrivateReference(
    GroupId group,
    OpId opId,
    String ref,
  ) async {
    // Reference writes have independent deadlines and may be retried during
    // shutdown; a stalled reference must not hold the ledger writer queue.
    if (!_sharePrepared) await _ensureShareStartup();
    _requireWritable(group);
    await _write(group, 'ref/${opId.toHex()}', ref);
  }

  Future<String?> privateReference(GroupId group, OpId opId) async =>
      await _read(group, 'ref/${opId.toHex()}') as String?;

  Future<BagatelleBackupSnapshot> exportBackup(GroupId group) async =>
      (await _backupCodec(group)).export(ledger, group);

  Future<void> noteBackup(GroupId group, String frontier) =>
      _groupWrite(group, () async {
        await (await _engine(group)).noteBackupExported(frontier);
        _changes.add(group);
      });

  Future<void> importBackup(GroupId group, Uint8List bytes) =>
      _groupWrite(group, () async {
        await (await _backupCodec(group))
            .importAndMerge(bytes, groupId: group, ledger: ledger);
        _changes.add(group);
        scheduleSync(group);
      });

  Future<BagatelleBackupCodec> _backupCodec(GroupId group) async {
    final secret = await keys.loadGroupSecret(group);
    if (secret == null) throw StateError('Missing group capability');
    try {
      return BagatelleBackupCodec(secret);
    } finally {
      secret.fillRange(0, secret.length, 0);
    }
  }

  Future<void> _closeEngine(GroupId group) async {
    if (_channels.remove(group) case final entry?) {
      for (final relay in entry.$2) {
        relay.close();
      }
      await entry.$1.close();
    }
  }

  Future<void> dispose() async {
    _acceptImports = false;
    for (final cancellation in _preparingImports) {
      cancellation.cancel();
    }
    await pendingRepayment._finishBeforeClose();
    _closing = true;
    _foregroundPoll?.cancel();
    await _shareChanges.cancel();
    for (final timer in _syncTimers.values) {
      timer.cancel();
    }
    _syncTimers.clear();
    _writeGen.clear();
    _syncedGen.clear();
    await _tail;
    // A direct state read can have started repair without entering _serial.
    await _shareStartup?.then<void>((_) {}, onError: (Object _) {});
    for (final group in _channels.keys.toList()) {
      await _closeEngine(group);
    }
    _projections.clear();
    _authorPublicKeys.clear();
    await pendingRepayment._close();
    await _changes.close();
  }
}

final class StaleExpenseEdit implements Exception {
  const StaleExpenseEdit();
}

final class ExpenseFrontierChanged implements Exception {
  const ExpenseFrontierChanged();
}

final class SettlementDebtChanged implements Exception {
  const SettlementDebtChanged(this.owed);

  final BigInt owed;
}

final class SettlementRequestChanged implements Exception {
  const SettlementRequestChanged();
}

final class PendingRepaymentBlocksRequest implements Exception {
  const PendingRepaymentBlocksRequest(this.status);
  final PendingRepaymentStatus status;
}

final class SettlementExpectation {
  const SettlementExpectation({
    required this.transfer,
    required this.owed,
    required this.request,
    this.withoutRequest = false,
    this.disputedSource,
  }) : assert(!withoutRequest || request == null);

  final SuggestedTransfer transfer;
  final BigInt owed;
  final OpenSettlementRequest? request;
  final bool withoutRequest;
  final DisputedRepaymentSource? disputedSource;
}

final class DisputedRepaymentSource {
  const DisputedRepaymentSource({
    required this.opId,
    required this.actor,
    required this.authorPublicKey,
    required this.reasonCode,
  });

  final OpId opId;
  final MemberId actor;
  final String authorPublicKey;
  final String reasonCode;

  bool matches(GroupProjection projection, SuggestedTransfer transfer) {
    final item = projection.settlements[opId];
    return item != null &&
        !item.isPosted &&
        item.contestReasonCode == reasonCode &&
        item.evidence == null &&
        item.record.payerId == transfer.debtorId &&
        item.record.payeeId == transfer.creditorId &&
        item.record.pocket == transfer.pocket &&
        (item.record.payerId == actor || item.record.payeeId == actor) &&
        projection.members[actor]?.authorXOnlyPubkeyHex == authorPublicKey;
  }
}

enum SettlementAction { confirm, contest, withdraw }

final class _SettlementActionExpectation {
  const _SettlementActionExpectation(this.target, this.actor, this.action);

  final ProjectedSettlement target;
  final MemberId actor;
  final SettlementAction action;

  LedgerOpPayload get payload => switch (action) {
    SettlementAction.confirm => SettlementConfirmed(
      settlementOpId: target.op.opId,
      acceptedEvidenceOpId: target.contestReasonCode == null
          ? null
          : target.evidenceSourceOpId,
    ),
    SettlementAction.contest => SettlementContested(
      settlementOpId: target.op.opId,
      reasonCode: 'disputed',
    ),
    SettlementAction.withdraw => SettlementWithdrawn(
      settlementOpId: target.op.opId,
    ),
  };

  void validate(GroupProjection projection, String author) {
    final current = projection.settlements[target.op.opId];
    if (current == null ||
        projection.members[actor]?.authorXOnlyPubkeyHex != author ||
        (actor != current.record.payerId && actor != current.record.payeeId) ||
        current.isPosted != target.isPosted ||
        current.contestReasonCode != target.contestReasonCode ||
        current.verificationStatus != target.verificationStatus ||
        current.evidenceSourceOpId != target.evidenceSourceOpId ||
        current.verificationStatus == VerificationStatus.payeeConfirmed) {
      throw const SettlementRequestChanged();
    }
    final mine = current.op.authorXOnlyPubkeyHex == author;
    final contested = current.contestReasonCode != null;
    final allowed = switch (action) {
      SettlementAction.confirm =>
        !mine &&
            (current.isPosted ||
                (contested && current.evidenceSourceOpId != null)),
      SettlementAction.contest => !mine && current.isPosted && !contested,
      SettlementAction.withdraw => mine && (current.isPosted || contested),
    };
    if (!allowed) throw const SettlementRequestChanged();
  }
}

Future<String> _publicKey(Uint8List private) {
  final copy = Uint8List.fromList(private);
  return runLedgerWork(() => _derivePublicKey(copy)).whenComplete(() {
    copy.fillRange(0, copy.length, 0);
  });
}

String _derivePublicKey(Uint8List secret) {
  try {
    return encodeLowerHex(const Secp256k1Adapter().deriveXOnlyPubkey(secret));
  } finally {
    secret.fillRange(0, secret.length, 0);
  }
}

({Uint8List secret, String publicKey}) _newSigningIdentity() {
  for (var attempt = 0; attempt < 16; attempt++) {
    final secret = randomBytes(32);
    try {
      final key = const Secp256k1Adapter().deriveXOnlyPubkey(secret);
      return (secret: secret, publicKey: encodeLowerHex(key));
    } on ArgumentError {
      secret.fillRange(0, secret.length, 0);
    }
  }
  throw StateError('Could not generate a signing key');
}

String _fragment(String value) {
  final trimmed = value.trim();
  if (trimmed.startsWith('#')) return trimmed;
  if (trimmed.startsWith('bagatelle=')) return '#$trimmed';
  final uri = Uri.tryParse(trimmed);
  return uri != null && uri.hasFragment ? '#${uri.fragment}' : trimmed;
}

Uint8List randomBytes(int length) {
  final random = Random.secure();
  return Uint8List.fromList(List.generate(length, (_) => random.nextInt(256)));
}
