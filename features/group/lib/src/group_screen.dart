import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/rendering.dart' show RenderSliverList;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:kit/kit.dart';
import 'package:ledger/ledger.dart';
import 'package:material_ui/material_ui.dart'
    show SelectableText, showModalBottomSheet;
import 'package:pay/pay.dart';
import 'package:primitives/primitives.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sync/sync.dart' show PublishResult;
import 'package:tricount/tricount.dart';

import 'amounts.dart';
import 'balances/balances_cubit.dart';
import 'expenses/expenses_cubit.dart';
import 'invite/invite_cubit.dart';
import 'l10n/app_localizations.dart';
import 'platform_io_native.dart'
    if (dart.library.js_interop) 'platform_io_web.dart';
import 'settings/group_settings_cubit.dart';
import 'settlement/settlement_cubit.dart';
import 'tricount_import.dart';
import 'workspace.dart';

part 'balances/balances_view.dart';
part 'expenses/expenses_view.dart';
part 'invite/invite_view.dart';
part 'settings/settings_view.dart';
part 'settlement/settlement_view.dart';
part 'settlement/request_view.dart';
part 'onboarding.dart';
part 'tricount_sheet.dart';

BagatelleLocalizations _l10n(BuildContext context) =>
    BagatelleLocalizations.of(context) ??
    lookupBagatelleLocalizations(
      Localizations.maybeLocaleOf(context) ?? const Locale('fr'),
    );

enum BackupSaveOutcome { confirmedSaved, handedOffUnconfirmed, cancelled }

enum JoinRequestShareOutcome { dismissed, unconfirmed }

class _InvitePrivacyScope extends StatefulWidget {
  const _InvitePrivacyScope({required this.onDispose, required this.child});

  final Future<void> Function() onDispose;
  final Widget child;

  @override
  State<_InvitePrivacyScope> createState() => _InvitePrivacyScopeState();
}

class _InvitePrivacyScopeState extends State<_InvitePrivacyScope> {
  @override
  Widget build(BuildContext context) => widget.child;

  @override
  void dispose() {
    unawaited(widget.onDispose());
    super.dispose();
  }
}

/// Explicit platform intents, replaceable by an in-memory port for widget tests.
class GroupIo {
  const GroupIo();

  Future<String?> readClipboard() async =>
      (await Clipboard.getData(Clipboard.kTextPlain))?.text;

  Future<void> copy(String text) => platformCopy(text);
  Future<void> copySensitive(String text) =>
      platformIsAndroid ? platformCopySensitive(text) : copy(text);

  Future<bool> shareSummary(String text, Rect? origin) async {
    if (platformCanShareSummary) {
      await share(text, origin);
      return false;
    }
    await copy(text);
    return true;
  }

  Future<void> share(String text, Rect? origin) async {
    await SharePlus.instance.share(
      ShareParams(text: text, sharePositionOrigin: origin),
    );
  }

  Future<JoinRequestShareOutcome> shareJoinRequest(
    String text,
    Rect? origin,
  ) async {
    final result = await SharePlus.instance.share(
      ShareParams(text: text, sharePositionOrigin: origin),
    );
    return result.status == ShareResultStatus.dismissed
        ? JoinRequestShareOutcome.dismissed
        : JoinRequestShareOutcome.unconfirmed;
  }

  Future<BackupSaveOutcome> saveBackup(
    Uint8List bytes,
    Rect? origin, {
    String name = 'group.bagatelle',
  }) async {
    if (kIsWeb) {
      platformDownloadBackup(bytes, name);
      return BackupSaveOutcome.handedOffUnconfirmed;
    }
    if (!platformIsAndroid) {
      try {
        final location = await getSaveLocation(suggestedName: name);
        if (location == null) return BackupSaveOutcome.cancelled;
        await platformWriteBackup(location.path, bytes);
        return BackupSaveOutcome.confirmedSaved;
      } on UnsupportedError {
        // Mobile file selectors can delegate export to the system share sheet.
      }
    }
    final file = XFile.fromData(
      bytes,
      mimeType: 'application/octet-stream',
      name: name,
    );
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [file],
        fileNameOverrides: [name],
        sharePositionOrigin: origin,
      ),
    );
    // Selecting a share target does not confirm it saved the file.
    return result.status == ShareResultStatus.dismissed
        ? BackupSaveOutcome.cancelled
        : BackupSaveOutcome.handedOffUnconfirmed;
  }

  Future<Uint8List?> openBackup() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'Bagatelle',
          extensions: ['bagatelle'],
          mimeTypes: ['application/octet-stream'],
          uniformTypeIdentifiers: ['public.data'],
          webWildCards: ['.bagatelle'],
        ),
      ],
    );
    if (file == null) return null;
    try {
      const maxBackupBytes = 64 * 1024 * 1024;
      final length = await file.length();
      if (length <= 0 || length > maxBackupBytes) {
        throw const FormatException('Invalid backup size');
      }
      // The backup codec authenticates and validates the actual file contents.
      // Android content providers may change the filename extension.
      final bytes = await file.readAsBytes();
      if (bytes.length != length) {
        throw const FormatException('Backup changed while reading');
      }
      return bytes;
    } finally {
      if (platformIsAndroid) await platformRemovePickedBackupCopy(file.path);
    }
  }
}

/// Owns the load for one sheet instance, without delaying the route push or
/// restarting its work when the keyboard, theme or surrounding group updates.
class _SheetLoad<T> extends StatefulWidget {
  const _SheetLoad({
    required this.load,
    required this.ready,
    required this.loading,
    required this.error,
  });

  final Future<T> Function() load;
  final Widget Function(T) ready;
  final String loading;
  final String error;

  @override
  State<_SheetLoad<T>> createState() => _SheetLoadState<T>();
}

class _SheetLoadState<T> extends State<_SheetLoad<T>> {
  late final Future<T> _loading = _load();

  Future<T> _load() async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) throw StateError('Sheet dismissed');
    return widget.load();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: _loading,
    builder: (context, snapshot) => switch (snapshot.connectionState) {
      ConnectionState.done when snapshot.hasError => Semantics(
        liveRegion: true,
        child: Text(widget.error),
      ),
      ConnectionState.done => widget.ready(snapshot.data as T),
      _ => _SheetActivity(widget.loading),
    },
  );
}

class _SheetActivity extends StatelessWidget {
  const _SheetActivity(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Row(
      children: [
        const KitActivity(),
        const SizedBox(width: 12),
        Flexible(child: Text(text)),
      ],
    ),
  );
}

class GroupScreen extends StatefulWidget {
  const GroupScreen({
    super.key,
    required this.workspace,
    this.initialGroup,
    this.consumeInitialFragment,
    this.invitationRevision = 0,
    this.onPrototype,
    this.onExitPrototype,
    this.insecureBrowser = false,
    this.readOnly = false,
    this.onActivateTab,
    this.activationError,
    this.io,
    this.onLocaleChanged,
    this.fetchTricount,
  });

  final GroupWorkspace workspace;
  final GroupId? initialGroup;
  final String? Function()? consumeInitialFragment;
  final int invitationRevision;
  final VoidCallback? onPrototype;
  final VoidCallback? onExitPrototype;
  final bool insecureBrowser;
  final bool readOnly;
  final Future<void> Function()? onActivateTab;
  final String? activationError;
  final GroupIo? io;
  final ValueChanged<Locale?>? onLocaleChanged;
  final Future<TricountPreview> Function(
    TricountShareLink link,
    TricountCancellation cancellation,
  )?
  fetchTricount;

  @override
  State<GroupScreen> createState() => _GroupScreenState();
}

typedef _GroupData = ({
  LocalLedgerGroup local,
  GroupProjection projection,
  Map<MemberId, String> names,
  Map<OpId, StoredLedgerOp> ops,
  MemberId? me,
  bool lostClaim,
  GroupCreated created,
  DurabilityState durability,
});

class _GroupScreenState extends State<GroupScreen> with WidgetsBindingObserver {
  late final _settings = GroupSettingsCubit(
    widget.workspace,
    onLanguageChanged: (code) =>
        widget.onLocaleChanged?.call(code == null ? null : Locale(code)),
  );
  BagatelleLocalizations get _t => _l10n(context);
  late final _balance = BalancesCubit(Pocket.sats);
  late final StreamSubscription<GroupId> _changes;
  GroupWorkspace get workspace => widget.workspace;
  GroupIo get io => widget.io ?? const GroupIo();
  GroupId? _group;
  _GroupData? _data;
  List<LocalLedgerGroup> _groups = const [];
  KitTab _tab = KitTab.expenses;
  Pocket? _expensesPocket;
  String? _message;
  String? _toastActionLabel;
  VoidCallback? _toastAction;
  bool _loading = true;
  RateSnapshot? _spot;
  Currency? _spotCurrency;
  Timer? _maintenance;
  static const _maintenanceInterval = Duration(seconds: 45);
  final _retentionRefreshed = <GroupId>{};
  final _retentionRefreshing = <GroupId>{};
  final _retentionRetryAt = <GroupId, DateTime>{};
  bool _backfilling = false;
  bool _backfillAgain = false;
  final _backfillCursor = <(GroupId, bool), OpId>{};
  Future<void>? _refreshing;
  bool _refreshAgain = false;
  bool _claimOpen = false;
  Timer? _toast;
  final _search = TextEditingController();
  final _expenseQuery = ValueNotifier('');
  final _expensesMobileScroll = ScrollController();
  final _expensesDesktopScroll = ScrollController();
  _ExpenseFeedPreparation? _expenseFeedPreparation;
  final _recentExpenseAnchor = GlobalKey();
  OpId? _recentExpense;
  Timer? _expenseHighlightTimer;
  bool _revealExpense = false;
  MemberId? _filterMember;
  KitCategoryKind? _filterCategory;
  bool _filtersOpen = false;
  final _quickWrites = <Object>{};
  final _shareStatus = ValueNotifier<(GroupId?, GroupShareState)>((
    null,
    GroupShareState.unknown,
  ));
  int _shareRead = 0;
  final _satsHintDismissed = ValueNotifier<bool>(false);
  final _inviteWaiting = ValueNotifier<bool>(false);
  String? _waitingInvite;
  bool _openingInvite = false;
  int _repaymentForms = 0;
  late final StreamSubscription<PendingRepayment> _repaymentUpdates;
  bool _backgrounding = false;
  bool _routeVisible = false;
  bool _foregroundReady = false;
  final _pendingVoidedExpenses = <OpId>{};
  Timer? _pendingVoidTimer;
  (GroupId, OpId)? _pendingVoidTarget;
  static const _voidUndoWindow = Duration(seconds: 8);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _backgrounding = _isHidden(WidgetsBinding.instance.lifecycleState);
    if (!widget.readOnly) workspace.setPublicationForeground(!_backgrounding);
    _repaymentUpdates = workspace.pendingRepayment.changes.listen((draft) {
      if (!mounted) return;
      setState(() {});
      if (draft.status == PendingRepaymentStatus.posted &&
          _group == draft.group) {
        _feedback(
          draft.privateReferenceFailed
              ? _t.settlementSavedWithoutPrivateRef
              : _t.repaymentRecorded,
        );
      }
    });
    _search.addListener(_updateExpenseQuery);
    _group = widget.initialGroup;
    _changes = workspace.changes.listen((group) {
      if (group == _group) {
        unawaited(_refresh());
        unawaited(_refreshShare(group));
      }
    });
    unawaited(_settings.loadPreferences());
    unawaited(_start());
    if (!widget.readOnly) {
      _maintenance = Timer.periodic(_maintenanceInterval, (_) {
        unawaited(_runMaintenance());
      });
    }
  }

  void _updateExpenseQuery() {
    _expenseQuery.value = _search.text.trim().toLowerCase();
  }

  Future<void> _runMaintenance() async {
    final id = _group;
    if (id == null || widget.readOnly || _backgrounding || !_routeVisible) {
      return;
    }
    unawaited(_backfill());
    if (!workspace.demo) {
      unawaited(_refreshRetention(id));
    }
  }

  Future<void> _refreshRetention(GroupId id) async {
    final retryAt = _retentionRetryAt[id];
    if (!mounted ||
        _retentionRefreshed.contains(id) ||
        (retryAt != null && workspace.clock().isBefore(retryAt)) ||
        !_retentionRefreshing.add(id)) {
      return;
    }
    try {
      await workspace.refreshRetention(id).then((result) {
        if (result == PublishResult.unchanged ||
            result == PublishResult.advertised) {
          _retentionRefreshed.add(id);
          _retentionRetryAt.remove(id);
        }
      });
    } on Object {
      // Retry on maintenance, never on a relay error's completion.
    } finally {
      _retentionRefreshing.remove(id);
      if (mounted && !_retentionRefreshed.contains(id)) {
        _retentionRetryAt[id] = workspace.clock().add(_maintenanceInterval);
      }
    }
  }

  Future<GroupId>? _joinInitialFragment() {
    if (widget.readOnly) return null;
    final fragment = widget.consumeInitialFragment?.call();
    if (fragment == null || fragment.isEmpty) return null;
    return workspace.join(fragment);
  }

  Future<void> _start() async {
    var joiningGroup = false;
    try {
      if (_joinInitialFragment() case final joining?) {
        _openingInvite = true;
        final group = await joining;
        if (!mounted) return;
        if (_group == null) {
          _group = group;
          joiningGroup = true;
        }
      }
    } on Object {
      if (!mounted) return;
      _message = _t.invalidInvitation;
    } finally {
      _openingInvite = false;
    }
    if (_group == null) {
      try {
        final last = await workspace.lastActiveGroup();
        if (!mounted) return;
        _group ??= last;
      } on Object {
        // A missing or damaged last-group preference must not hide the error.
      }
    }
    if (!mounted) return;
    unawaited(_refreshShare(_group));
    await _refresh();
    if (!mounted || widget.readOnly) return;
    _foregroundReady = true;
    _updateForegroundSync();
    if (_data case final data?) {
      _activate(data.local.groupId);
      final restoringRequest =
          data.me == null &&
          await workspace.pendingMember(data.local.groupId) != null;
      if (!mounted || _group != data.local.groupId) return;
      if ((joiningGroup || restoringRequest) && data.me == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _group == data.local.groupId) {
            unawaited(_claimSheet(context, _data ?? data));
          }
        });
      }
    }
    _openWaitingInvite();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wasVisible = _routeVisible;
    _routeVisible = TickerMode.valuesOf(context).enabled;
    _updateForegroundSync();
    if (!wasVisible && _routeVisible && _data != null) {
      unawaited(_backfill());
    }
  }

  void _updateForegroundSync() {
    if (widget.readOnly) return;
    workspace.setForegroundSyncGroup(
      _foregroundReady && _routeVisible && !_backgrounding ? _group : null,
    );
  }

  @override
  void didUpdateWidget(GroupScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.invitationRevision != oldWidget.invitationRevision) {
      final fragment = widget.readOnly
          ? null
          : widget.consumeInitialFragment?.call();
      if (fragment != null) {
        final revision = widget.invitationRevision;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && revision == widget.invitationRevision) {
            unawaited(_openInvite(context, fragment));
          }
        });
      }
    }
  }

  void _activate(GroupId group) {
    if (!widget.readOnly && !workspace.demo) {
      unawaited(workspace.activate(group).catchError((Object _) {}));
    }
  }

  bool _groupTransitionBlocked({bool protectCleanExpense = false}) =>
      _claimOpen ||
      _repaymentForms != 0 ||
      _expenseForms.any(
        (key) =>
            protectCleanExpense || key.currentState?.hasUnsavedInput == true,
      );

  bool get _incomingInviteBlocked =>
      _openingGroupSheets != 0 ||
      _groupSheets.isNotEmpty ||
      _protectedInviteSheets != 0 ||
      _groupTransitionBlocked(protectCleanExpense: true);

  void _retainInvite(String fragment) {
    // A blocked sheet holds one invitation, not a queue: newest wins.
    _waitingInvite = fragment;
    _inviteWaiting.value = true;
  }

  void _openWaitingInvite() {
    if (!mounted || _openingInvite || _incomingInviteBlocked) {
      return;
    }
    if (_waitingInvite case final fragment?) {
      _waitingInvite = null;
      _inviteWaiting.value = false;
      unawaited(_openInvite(context, fragment));
    }
  }

  Future<bool> _select(GroupId? id) async {
    if (!mounted || _groupTransitionBlocked()) return false;
    _flushPendingVoid();
    _expenseHighlightTimer?.cancel();
    setState(() {
      _recentExpense = null;
      _revealExpense = false;
      _group = id;
      _data = null;
      _expensesPocket = null;
      _tab = KitTab.expenses;
      _loading = id != null;
      _message = null;
      _search.clear();
      _filterMember = null;
      _filterCategory = null;
      _filtersOpen = false;
    });
    _shareStatus.value = (id, GroupShareState.unknown);
    unawaited(_refreshShare(id));
    _updateForegroundSync();
    if (id != null) _activate(id);
    await _refresh();
    final selected = mounted && _group == id;
    if (selected) unawaited(_backfill());
    return selected;
  }

  Future<void> _refreshShare(GroupId? group) async {
    final read = ++_shareRead;
    if (group == null) return;
    GroupShareState result;
    try {
      result = await workspace.shareState(group);
    } on Object {
      result = GroupShareState.unknown;
    }
    if (!mounted || _group != group || read != _shareRead) return;
    _shareStatus.value = (group, result);
  }

  Future<void> _refresh() {
    _refreshAgain = true;
    return _refreshing ??= _drainRefresh();
  }

  Future<void> _drainRefresh() async {
    try {
      await Future<void>.value();
      while (mounted && _refreshAgain) {
        _refreshAgain = false;
        await _refreshOnce();
      }
    } finally {
      _refreshing = null;
    }
  }

  Future<void> _refreshOnce() async {
    if (!mounted) return;
    final id = _group;
    try {
      final groups = await workspace.listGroups();
      if (!mounted || _group != id) return;
      _groups = groups;
    } on Object {
      // A catalogue failure must not discard the last readable group list.
    }
    if (!mounted || _group != id) return;
    _GroupData? data;
    if (id != null) {
      try {
        data = await _readGroupData(id);
        if (!mounted || _group != id) return;
        if (_expensesPocket == null && data != null) {
          final fiat = Pocket.fiat(data.created.defaultFiatCurrency);
          final startsInSats = await workspace.startsInSats(id);
          if (!mounted || _group != id) return;
          _expensesPocket = startsInSats ? Pocket.sats : fiat;
          _balance.select(_expensesPocket!);
        }
      } on Object {
        // Do not substitute an empty or previously cached journal.
        data = null;
      }
    }
    if (!mounted || _group != id) return;
    setState(() {
      _data = data;
      _loading = false;
    });
    if (data != null && _spotCurrency != data.created.defaultFiatCurrency) {
      final currency = _spotCurrency = data.created.defaultFiatCurrency;
      unawaited(_refreshSpot(currency));
    }
  }

  Future<_GroupData?> _readGroupData(GroupId id) async {
    final local = await workspace.ledger.readLocalGroup(id);
    final rows = await workspace.ledger.readOps(id);
    final projection = workspace.projectJournal(id, rows);
    final created = projection.genesis?.payload;
    if (local == null || created is! GroupCreated) return null;
    if (!widget.readOnly) await workspace.discardClaimKeys(id, projection);
    final storedMe = await workspace.currentMember(id);
    final boundKey = projection.members[storedMe]?.authorXOnlyPubkeyHex;
    final matches =
        storedMe != null &&
        boundKey != null &&
        boundKey == await workspace.memberPublicKey(id, storedMe);
    if (!mounted || _group != id) return null;
    return (
      local: local,
      projection: projection,
      names: await workspace.names(
        id,
        local: local,
        rows: rows,
        projection: projection,
      ),
      ops: {for (final row in rows) row.op.opId: row},
      me: matches ? storedMe : null,
      lostClaim: storedMe != null && !matches,
      created: created,
      durability: await workspace.durability(id),
    );
  }

  Future<void> _refreshSpot(Currency currency) async {
    RateSnapshot? spot;
    try {
      spot = await workspace
          .spotQuote(currency)
          .timeout(const Duration(seconds: 8));
    } on Object {
      // No hypothetical amount is displayed when there is no quote.
    }
    if (mounted && currency == _spotCurrency) setState(() => _spot = spot);
  }

  Future<void> _backfill() async {
    final id = _group;
    bool active() =>
        mounted &&
        _group == id &&
        _canWrite &&
        !_backgrounding &&
        _routeVisible;
    if (id == null || !active()) return;
    if (_backfilling) {
      _backfillAgain = true;
      return;
    }
    _backfilling = true;
    try {
      final projection = await workspace.project(id);
      if (!active()) return;
      // Two-pocket expenses can use T0 for savings analytics even though
      // missing rates never make their fiat balances provisional.
      final provisional = {
        for (final expense in projection.provisionalExpenses) expense.opId,
      };
      final analytics = {
        for (final line in projection.timeTravelSummary(null))
          if (line.pocket != Pocket.sats &&
              line.t0Rate?.finality != RateFinality.finalized)
            line.opId,
      };
      Iterable<ProjectedExpense> rotate(Set<OpId> pending, bool urgent) sync* {
        final queue =
            projection.expenses
                .where(
                  (row) =>
                      pending.contains(row.effectiveOpId) &&
                      row.expense.pocket != Pocket.sats &&
                      row.t0Rate?.finality != RateFinality.finalized &&
                      !projection.finalizedExpenseRates.containsKey(
                        row.effectiveOpId,
                      ),
                )
                .toList()
              ..sort((a, b) => a.effectiveOpId.compareTo(b.effectiveOpId));
        final cursor = _backfillCursor[(id, urgent)];
        final next = cursor == null
            ? 0
            : queue.indexWhere(
                (row) => row.effectiveOpId.compareTo(cursor) > 0,
              );
        final offset = next < 0 ? 0 : next;
        yield* queue.skip(offset);
        yield* queue.take(offset);
      }

      final eligible = [
        ...rotate(provisional, true),
        ...rotate(analytics.difference(provisional), false),
      ];
      if (eligible.isEmpty) return;
      // The pricer's canonical historical cache key is currency and T0 UTC
      // minute. Reuse only that exact period, not a later quote on the same day.
      final quotes = <(Currency, int), RateSnapshot?>{};
      for (var seen = 0; seen < eligible.length && seen < 16; seen++) {
        if (!active()) return;
        final row = eligible[seen];
        final expense = row.expense;
        final key = (expense.pocket.currency, expense.occurredAtUtcMinute);
        if (!quotes.containsKey(key)) {
          if (quotes.length == 4) break;
          quotes[key] = await historicalRate(
            workspace,
            key.$1,
            key.$2,
            timeout: const Duration(seconds: 12),
          );
        }
        final quote = quotes[key];
        if (!active()) return;
        _backfillCursor[(id, provisional.contains(row.effectiveOpId))] =
            row.effectiveOpId;
        if (quote?.finality == RateFinality.finalized) {
          final latest = await workspace.project(id);
          if (!active()) return;
          final latestRow = latest.expenses
              .where((item) => item.effectiveOpId == row.effectiveOpId)
              .firstOrNull;
          if (latestRow == null ||
              (latestRow.t0Rate != null &&
                  latestRow.t0Rate!.finality != RateFinality.provisional) ||
              latest.finalizedExpenseRates.containsKey(row.effectiveOpId)) {
            continue;
          }
          await workspace.append(
            id,
            ExpenseRateFinalized(
              expenseOpId: row.effectiveOpId,
              rateSnapshot: quote!,
            ),
          );
        }
      }
    } on Object {
      // Retained provisional expenses are retried on the next maintenance tick.
    } finally {
      _backfilling = false;
      if (_backfillAgain) {
        _backfillAgain = false;
        // A different group may now own the visible screen.
        if (mounted) unawaited(_backfill());
      }
    }
  }

  bool _isHidden(AppLifecycleState? state) =>
      state == AppLifecycleState.hidden ||
      state == AppLifecycleState.paused ||
      state == AppLifecycleState.detached;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final wasHidden = _backgrounding;
    _backgrounding = _isHidden(state);
    if (!widget.readOnly) {
      if (state == AppLifecycleState.hidden ||
          state == AppLifecycleState.paused) {
        _flushPendingVoid();
      }
      if (_backgrounding) _updateForegroundSync();
      // Losing focus is not backgrounding: system overlays can be dismissed
      // while the user is still within the repayment undo window.
      workspace.setPublicationForeground(!_backgrounding);
      if (!_backgrounding) {
        _updateForegroundSync();
        if (wasHidden) unawaited(_backfill());
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_repaymentUpdates.cancel());
    if (!widget.readOnly) {
      workspace.setForegroundSyncGroup(null);
      unawaited(workspace.pendingRepayment.flush());
    }
    _maintenance?.cancel();
    _toast?.cancel();
    _flushPendingVoid(dismissToast: false);
    _search.dispose();
    _expenseQuery.dispose();
    _shareStatus.dispose();
    _satsHintDismissed.dispose();
    _waitingInvite = null;
    _inviteWaiting.dispose();
    _expensesMobileScroll.dispose();
    _expensesDesktopScroll.dispose();
    _expenseHighlightTimer?.cancel();
    unawaited(_changes.cancel());
    unawaited(_settings.close());
    unawaited(_balance.close());
    super.dispose();
  }

  void _feedback(
    String? text, {
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = const Duration(seconds: 5),
  }) {
    _toast?.cancel();
    if (!mounted) return;
    setState(() {
      _message = text;
      _toastActionLabel = text == null ? null : actionLabel;
      _toastAction = text == null ? null : onAction;
    });
    if (text != null) {
      _toast = Timer(duration, () => _feedback(null));
    }
  }

  void _flushPendingVoid({bool dismissToast = true}) {
    if (_pendingVoidTarget case final target?) {
      _pendingVoidTimer?.cancel();
      _pendingVoidTimer = null;
      _pendingVoidTarget = null;
      if (dismissToast && _toastAction == _cancelPendingVoid) _feedback(null);
      unawaited(_commitVoidExpense(target.$1, target.$2));
    }
  }

  void _scheduleVoidExpense(GroupId groupId, OpId rootOpId) {
    _flushPendingVoid();
    _change(() => _pendingVoidedExpenses.add(rootOpId));
    _pendingVoidTarget = (groupId, rootOpId);
    _pendingVoidTimer = Timer(_voidUndoWindow, _flushPendingVoid);
    _feedback(
      _t.expenseDeleted,
      actionLabel: _t.undoAction,
      duration: _voidUndoWindow,
      onAction: _cancelPendingVoid,
    );
  }

  void _cancelPendingVoid() {
    _pendingVoidTimer?.cancel();
    _pendingVoidTimer = null;
    final target = _pendingVoidTarget;
    _pendingVoidTarget = null;
    if (target != null) {
      _change(() => _pendingVoidedExpenses.remove(target.$2));
    }
    _feedback(null);
  }

  Future<void> _commitVoidExpense(GroupId groupId, OpId rootOpId) async {
    try {
      await workspace.append(groupId, OpVoided(targetOpId: rootOpId));
    } on Object {
      _change(() => _pendingVoidedExpenses.remove(rootOpId));
      _feedback(_t.actionFailed);
      return;
    }
    _change(() => _pendingVoidedExpenses.remove(rootOpId));
  }

  void _change(VoidCallback action) {
    if (mounted) setState(action);
  }

  Future<void> _act(Future<void> Function() action, {String? done}) async {
    _feedback(null);
    try {
      await action();
      if (done != null) {
        _feedback(done);
      }
    } on Object {
      _feedback(_t.actionFailed);
    }
  }

  Future<String?> _pasteOrPrompt(
    BuildContext context,
    String label, {
    bool privateEntry = false,
  }) async {
    try {
      final text = (await io.readClipboard())?.trim();
      if (text != null && text.isNotEmpty) return text;
    } on Object {
      // Unavailable or denied clipboard access still allows manual input.
    }
    if (!context.mounted) return null;
    final t = _l10n(context);
    final open = privateEntry ? _protectedInviteSheet<String> : _sheet<String>;
    return open(
      context,
      (_) => _TextForm(
        heading: t.pasteManually,
        label: label,
        action: t.useAction,
        autofocus: true,
        privateEntry: privateEntry,
      ),
    );
  }

  final _groupSheets = <ModalRoute<Object?>>{};
  final _expenseForms = <GlobalKey<_ExpenseFormState>>{};
  int _openingGroupSheets = 0;
  int _protectedInviteSheets = 0;

  Future<T?> _protectedInviteSheet<T>(
    BuildContext anchor,
    WidgetBuilder content, {
    bool dismissible = true,
  }) async {
    var ownsProtection = false;
    Future<void> release() async {
      if (--_protectedInviteSheets == 0) {
        try {
          await platformSetInviteProtected(false);
        } finally {
          _openWaitingInvite();
        }
      }
    }

    try {
      if (_protectedInviteSheets++ == 0) {
        await platformSetInviteProtected(true);
      }
      if (!anchor.mounted) return null;
      return await _sheet<T>(anchor, (context) {
        ownsProtection = true;
        return _InvitePrivacyScope(onDispose: release, child: content(context));
      }, dismissible: dismissible);
    } finally {
      if (!ownsProtection) await release();
    }
  }

  Future<T?> _sheet<T>(
    BuildContext anchor,
    WidgetBuilder content, {
    bool hideWhenCovered = false,
    bool dismissible = true,
  }) async {
    if (_message != null) _feedback(null);
    _flushPendingVoid();
    _openingGroupSheets++;
    var registered = false;
    try {
      return await showModalBottomSheet<T>(
        context: anchor,
        isDismissible: dismissible,
        enableDrag: dismissible,
        isScrollControlled: true,
        backgroundColor: const Color(0x00000000),
        elevation: 0,
        constraints: const BoxConstraints(maxWidth: 560),
        useSafeArea: true,
        builder: (context) =>
            BlocBuilder<GroupSettingsCubit, GroupSettingsState>(
              bloc: _settings,
              builder: (context, settings) => KitTheme(
                brightness: settings.brightness,
                bitcoinUnit: settings.bitcoinUnit,
                strings: KitStrings.forLocale(
                  Localizations.maybeLocaleOf(context) ?? const Locale('fr'),
                ),
                child: Builder(
                  builder: (context) {
                    final route = ModalRoute.of(context);
                    if (route != null && !registered) {
                      registered = true;
                      _openingGroupSheets--;
                      _groupSheets.add(route);
                      unawaited(
                        route.completed.then<void>((_) {
                          _groupSheets.remove(route);
                          _openWaitingInvite();
                        }),
                      );
                    }
                    final type = KitTheme.typeOf(context);
                    final panel = DecoratedBox(
                      position: hideWhenCovered
                          ? DecorationPosition.foreground
                          : DecorationPosition.background,
                      decoration: BoxDecoration(
                        color: hideWhenCovered ? null : type.colors.field,
                        border: Border(
                          top: BorderSide(
                            color: hideWhenCovered
                                ? type.colors.secondary
                                : type.colors.hairline,
                          ),
                        ),
                      ),
                      child: SafeArea(
                        top: false,
                        child: DefaultTextStyle(
                          style: type.body,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _pendingRepaymentNotice(context),
                              ValueListenableBuilder(
                                valueListenable: _inviteWaiting,
                                builder: (context, waiting, _) => waiting
                                    ? Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          16,
                                          4,
                                          16,
                                          4,
                                        ),
                                        child: Semantics(
                                          liveRegion: true,
                                          child: Text(
                                            _l10n(context).retainedInvitation,
                                            style: type.caption,
                                          ),
                                        ),
                                      )
                                    : const SizedBox.shrink(),
                              ),
                              Flexible(child: Builder(builder: content)),
                            ],
                          ),
                        ),
                      ),
                    );
                    return hideWhenCovered
                        ? Visibility.maintain(
                            visible: ModalRoute.of(context)?.isCurrent ?? true,
                            child: panel,
                          )
                        : panel;
                  },
                ),
              ),
            ),
      );
    } finally {
      if (!registered) {
        _openingGroupSheets--;
        _openWaitingInvite();
      }
    }
  }

  Future<T?> _listSheet<T>(
    BuildContext context,
    String name,
    List<Widget> Function(BuildContext) children, {
    bool navigationPage = false,
  }) => _sheet<T>(
    context,
    (sheet) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom),
      child: SizedBox(
        height:
            MediaQuery.sizeOf(sheet).height *
            (navigationPage && MediaQuery.sizeOf(sheet).width < 600
                ? .90
                : .72),
        child: Column(
          children: [
            KitSheetHeader(
              title: name,
              onBack: navigationPage ? () => Navigator.pop(sheet) : null,
              onDismiss: () => Navigator.pop(sheet),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                children: children(sheet),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Rect? _shareOrigin(BuildContext context) {
    final render = context.findRenderObject();
    return render is RenderBox && render.hasSize
        ? render.localToGlobal(Offset.zero) & render.size
        : null;
  }

  String _name(MemberId id) => _data?.names[id] ?? id.value;

  String _memberLabel(_GroupData data, MemberId id) =>
      id == data.me ? _t.youMember : (data.names[id] ?? id.value);

  KitParticipantMark _memberMark(_GroupData data, MemberId id) =>
      KitParticipantMark(id: id, initials: _memberInitial(data, id));

  String _memberInitial(_GroupData data, MemberId id) {
    final name = data.names[id]?.trim();
    return name == null || name.isEmpty
        ? '?'
        : String.fromCharCode(name.runes.first).toUpperCase();
  }

  Set<OpId> _awaitingRate(_GroupData data) {
    if (data.created.accountingPolicy != AccountingPolicy.satsStandardAtT0) {
      return const {};
    }
    final unresolved = data.projection.provisionalExpenses
        .map((op) => op.opId)
        .toSet();
    return {
      for (final item in data.projection.expenses)
        if (unresolved.contains(item.effectiveOpId) &&
            item.t0Rate?.finality != RateFinality.finalized)
          item.effectiveOpId,
    };
  }

  void _selectPocket(Pocket pocket) {
    _change(() => _expensesPocket = pocket);
    _balance.select(pocket);
  }

  void _toggleExpenseFilters() {
    _change(() => _filtersOpen = !_filtersOpen);
    if (_filtersOpen) {
      for (final controller in [
        _expensesMobileScroll,
        _expensesDesktopScroll,
      ]) {
        if (controller.hasClients) controller.jumpTo(0);
      }
    }
  }

  String _pocketTitle(Pocket pocket, BagatelleLocalizations t) =>
      switch (pocket.currency) {
        Currency.sats => t.bitcoin,
        Currency.eur => t.euros,
        final currency => currency.code,
      };

  KitPocketSelector _pocketSelector(
    BuildContext context,
    Pocket fiat,
    Pocket active,
    KitTab tab,
  ) {
    final t = _l10n(context);
    return KitPocketSelector(
      pockets: [kitPocket(fiat), KitPocket.sats],
      active: kitPocket(active),
      onChanged: (pocket) => _selectPocket(pocket.isSats ? Pocket.sats : fiat),
      segmentLabels: (pocket) {
        final destination = switch ((pocket.isSats, fiat.currency, tab)) {
          (true, _, KitTab.expenses) => t.showBitcoinExpenses,
          (true, _, KitTab.balances) => t.showBitcoinBalances,
          (false, Currency.eur, KitTab.expenses) => t.showFiatExpenses,
          (false, Currency.eur, KitTab.balances) => t.showFiatBalances,
          (false, _, KitTab.expenses) => t.showCurrencyExpenses(pocket.code),
          (false, _, KitTab.balances) => t.showCurrencyBalances(pocket.code),
        };
        return (
          title: _pocketTitle(pocket.isSats ? Pocket.sats : fiat, t),
          destination: destination,
        );
      },
    );
  }

  bool get _canWrite =>
      !widget.readOnly &&
      _data?.me != null &&
      !workspace.groupDegraded(_data!.local.groupId);

  Widget _note(String text) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    child: Semantics(liveRegion: true, child: Text(text)),
  );

  Widget _mainInviteNotice(BuildContext context) =>
      ValueListenableBuilder<bool>(
        valueListenable: _inviteWaiting,
        builder: (context, waiting, _) {
          if (!_openingInvite && !waiting) return const SizedBox.shrink();
          final t = _l10n(context);
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Semantics(
              liveRegion: true,
              child: Row(
                children: [
                  if (_openingInvite && !waiting) ...[
                    const KitActivity(),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Text(
                      waiting ? t.retainedInvitation : t.openingInvitation,
                      style: KitTheme.typeOf(context).body,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<GroupSettingsCubit, GroupSettingsState>(
        bloc: _settings,
        builder: (context, settings) => KitTheme(
          brightness: settings.brightness,
          bitcoinUnit: settings.bitcoinUnit,
          strings: KitStrings.forLocale(
            Localizations.maybeLocaleOf(context) ?? const Locale('fr'),
          ),
          child: KitSystemBars(
            brightness: settings.brightness,
            child: Builder(
              builder: (context) {
                final type = KitTheme.typeOf(context);
                final t = _l10n(context);
                final data = _data;
                return ColoredBox(
                  color: type.colors.field,
                  child: SafeArea(
                    child: DefaultTextStyle(
                      style: type.body,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Column(
                            children: [
                              if (widget.readOnly) ...[
                                _note(t.readOnlyNotice),
                                if (widget.onActivateTab case final activate?)
                                  KitTextControl(
                                    t.activateTab,
                                    onTap: activate,
                                  ),
                                if (widget.activationError case final error?)
                                  _note(error),
                              ] else if (widget.insecureBrowser) ...[
                                if (_message != t.insecureBrowserNotice)
                                  _note(t.insecureBrowserNotice),
                              ] else if (workspace.temporary)
                                _note(t.temporarySessionNotice),
                              if (data != null &&
                                  workspace.groupDegraded(data.local.groupId))
                                _note(t.degradedGroup),
                              _pendingRepaymentNotice(context),
                              if (!widget.readOnly &&
                                  data != null &&
                                  data.lostClaim)
                                KitTextControl(
                                  t.lostClaimNotice,
                                  onTap: () =>
                                      unawaited(_claimSheet(context, data)),
                                ),
                              Expanded(
                                child: _loading
                                    ? Center(child: Text(t.loading))
                                    : data != null
                                    ? _active(context, data)
                                    : _group != null
                                    ? _unavailableGroup(context)
                                    : _welcome(context),
                              ),
                              if (data == null) _mainInviteNotice(context),
                            ],
                          ),
                          if (_message case final text?)
                            KitFloatingToast(
                              message: text,
                              actionLabel: _toastActionLabel,
                              onAction: _toastAction,
                              onDismiss: () => _feedback(null),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );

  Widget _unavailableGroup(BuildContext context) {
    final t = _l10n(context);
    final local = _groups.where((group) => group.groupId == _group).firstOrNull;
    return Center(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(24),
        children: [
          if (local != null)
            Text(
              local.localTitle,
              style: KitTheme.typeOf(context).style(24, weight: 700),
            ),
          _note(t.degradedGroup),
          KitTextControl(
            t.allMyGroups,
            primary: true,
            onTap: () => unawaited(_switcher(context)),
          ),
        ],
      ),
    );
  }

  Widget _active(BuildContext context, _GroupData data) =>
      BlocBuilder<BalancesCubit, Pocket>(
        bloc: _balance,
        builder: (context, balancePocket) => LayoutBuilder(
          builder: (context, constraints) => AdaptiveScaffold(
            groupName: data.local.localTitle,
            expenses: ValueListenableBuilder(
              valueListenable: _expenseQuery,
              builder: (context, query, _) => _expenses(
                context,
                data,
                query: query,
                hero: constraints.maxWidth < 840,
              ),
            ),
            balances: _balances(context, data, balancePocket),
            activeTab: _tab,
            onTabChanged: (tab) => setState(() => _tab = tab),
            onAddExpense: () {
              if (_canWrite) {
                unawaited(_expenseSheet(context, data));
              } else if (workspace.groupDegraded(data.local.groupId)) {
                _feedback(_l10n(context).degradedGroup);
              } else if (!widget.readOnly) {
                unawaited(_claimSheet(context, data, addExpenseAfter: true));
              } else {
                _feedback(_l10n(context).readOnlyAddExpense);
              }
            },
            onOpenGroups: () => unawaited(_switcher(context)),
            onOpenMenu: () => unawaited(_settingsSheet(context, data)),
            onSearch: _toggleExpenseFilters,
            searchLabel: _l10n(context).searchAndFilter,
            notice: _mainInviteNotice(context),
            mobileNotice: _recentExpense == null || _tab != KitTab.expenses
                ? null
                : KitCommandNotice(
                    _l10n(context).expenseAdded,
                    onDismiss: _dismissExpenseNotice,
                  ),
            onExitPrototype: widget.onExitPrototype,
          ),
        ),
      );
}
