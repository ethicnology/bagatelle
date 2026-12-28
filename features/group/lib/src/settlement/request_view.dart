part of '../group_screen.dart';

extension _RepaymentRequests on _GroupScreenState {
  Future<void> _openRepaymentRequest(
    BuildContext context,
    _GroupData data,
    SuggestedTransfer transfer, {
    OpenSettlementRequest? request,
    SettlementCubit? recording,
  }) async {
    final group = data.local.groupId;
    final t = _l10n(context);
    final created = request == null;
    final key = (
      group,
      transfer.pocket,
      transfer.debtorId,
      transfer.creditorId,
      'request',
    );
    if (!_quickWrites.add(key)) return;
    try {
      final String id;
      if (request != null) {
        id = request.request.requestId;
      } else {
        final counted = await workspace.project(group);
        if (workspace.requestUsesUncountedDebt(group, counted, transfer)) {
          if (mounted && _group == group) {
            _feedback(t.repaymentRequestWaitForBalance);
          }
          return;
        }
        final cubit = SettlementCubit(workspace, group, l10n: t);
        try {
          id = await cubit.request(transfer);
        } finally {
          await cubit.close();
        }
      }
      if (!context.mounted || _group != group) return;
      if (created && recording != null && !recording.isClosed) {
        final projection = await workspace.project(group);
        final saved = workspace.settlementRequest(projection, transfer, id: id);
        if (saved != null && !recording.isClosed) {
          recording.reviewKnownRequest(saved);
        }
      }
      if (!mounted || !context.mounted || _group != group) return;
      FocusManager.instance.primaryFocus?.unfocus();
      final reviewed = await _sheet<_ReminderSnapshot>(
        this.context,
        (sheet) => _RepaymentRequestPanel(
          workspace: workspace,
          group: group,
          transfer: transfer,
          requestId: id,
          created: created,
          returnsToForm: recording != null,
          io: io,
          shareOrigin: _shareOrigin,
        ),
      );
      if (reviewed == null || !context.mounted || _group != group) return;
      await _recordSheet(
        context,
        data,
        SettlementExpectation(
          transfer: reviewed.transfer,
          owed: reviewed.transfer.amount,
          request: reviewed.request,
        ),
        initialAmount: reviewed.request.remainingAmount,
      );
    } on PendingRepaymentBlocksRequest catch (error) {
      if (mounted && _group == group) {
        _feedback(_requestBlockMessage(t, error.status));
      }
    } on Object {
      if (mounted && _group == group) _feedback(t.settlementChangedError);
    } finally {
      _quickWrites.remove(key);
    }
  }
}

String _requestBlockMessage(
  BagatelleLocalizations t,
  PendingRepaymentStatus status,
) => switch (status) {
  PendingRepaymentStatus.failed =>
    '${t.settlementSaveError} ${t.pendingRepaymentFinishFirst}',
  PendingRepaymentStatus.needsReview =>
    '${t.settlementChangedError} ${t.pendingRepaymentFinishFirst}',
  PendingRepaymentStatus.checking => t.pendingRepaymentChecking,
  PendingRepaymentStatus.uncertain => t.pendingRepaymentUncertain,
  _ => t.repaymentRequestBlocked,
};

typedef _ReminderSnapshot = ({
  SuggestedTransfer transfer,
  OpenSettlementRequest request,
  String amount,
  String name,
  String text,
});

class _RepaymentRequestPanel extends StatefulWidget {
  const _RepaymentRequestPanel({
    required this.workspace,
    required this.group,
    required this.transfer,
    required this.requestId,
    required this.created,
    required this.returnsToForm,
    required this.io,
    required this.shareOrigin,
  });

  final GroupWorkspace workspace;
  final GroupId group;
  final SuggestedTransfer transfer;
  final String requestId;
  final bool created;
  final bool returnsToForm;
  final GroupIo io;
  final Rect? Function(BuildContext) shareOrigin;

  @override
  State<_RepaymentRequestPanel> createState() => _RepaymentRequestPanelState();
}

class _RepaymentRequestPanelState extends State<_RepaymentRequestPanel> {
  late final StreamSubscription<GroupId> _writes;
  late final StreamSubscription<PendingRepayment> _drafts;
  _ReminderSnapshot? _snapshot;
  String? _copiedText;
  bool _busy = false;
  bool _loading = true;
  bool _error = false;
  int _revision = 0;
  late BitcoinUnit _unit;
  late BagatelleLocalizations _strings;

  @override
  void initState() {
    super.initState();
    _writes = widget.workspace.changes
        .where((group) => group == widget.group)
        .listen((_) => unawaited(_refresh()));
    _drafts = widget.workspace.pendingRepayment.changes
        .where((draft) => draft.group == widget.group)
        .listen((_) => unawaited(_refresh()));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _unit = KitTheme.bitcoinUnitOf(context);
    _strings = _l10n(context);
    unawaited(_refresh());
  }

  @override
  void dispose() {
    unawaited(_writes.cancel());
    unawaited(_drafts.cancel());
    super.dispose();
  }

  Future<_ReminderSnapshot?> _read() async {
    final workspace = widget.workspace;
    final group = widget.group;
    final transfer = widget.transfer;
    final unit = _unit;
    final strings = _strings;
    final projection = await workspace.project(group);
    final member = await workspace.boundMember(group, projection);
    if (member != transfer.creditorId) return null;
    final local = await workspace.ledger.readLocalGroup(group);
    if (local == null) return null;
    final names = await workspace.names(group, projection: projection);
    if (!identical(await workspace.project(group), projection)) return null;
    final request = workspace.settlementRequest(
      projection,
      transfer,
      id: widget.requestId,
      preview: workspace.repaymentPreview(group, projection),
    );
    final offered = workspace
        .offeredTransfers(group, projection, transfer.pocket)
        .where(
          (item) =>
              item.creditorId == transfer.creditorId &&
              item.debtorId == transfer.debtorId,
        )
        .firstOrNull;
    if (request == null ||
        offered == null ||
        request.remainingAmount > offered.amount) {
      return null;
    }
    final name = names[transfer.debtorId] ?? transfer.debtorId.value;
    final amount = _settlementAmountText(
      request.remainingAmount,
      transfer.pocket,
      unit,
      strings,
    );
    return (
      transfer: offered,
      request: request,
      amount: amount,
      name: name,
      text: strings.repaymentReminderText(amount, name, local.localTitle),
    );
  }

  void _publish(_ReminderSnapshot? next) {
    if (_snapshot?.text != next?.text) _copiedText = null;
    _snapshot = next;
    _loading = false;
  }

  Future<void> _refresh() async {
    final revision = ++_revision;
    _ReminderSnapshot? value;
    try {
      value = await _read();
    } on Object {
      // A stale or unavailable projection must never yield a copyable text.
    }
    if (!mounted || revision != _revision) return;
    setState(() => _publish(value));
  }

  Future<void> _share({required bool copy}) async {
    final displayed = _snapshot;
    if (_busy || displayed == null) return;
    final origin = widget.shareOrigin(context);
    final route = ModalRoute.of(context);
    setState(() {
      _busy = true;
      _error = false;
    });
    try {
      final latest = await _read();
      if (!mounted || route?.isCurrent != true) return;
      if (latest == null ||
          latest.text != displayed.text ||
          latest.request.op.opId != displayed.request.op.opId ||
          latest.transfer.amount != displayed.transfer.amount) {
        setState(() {
          _publish(latest);
          _error = true;
        });
        return;
      }
      final copied = copy
          ? await widget.io.copy(latest.text).then((_) => true)
          : await widget.io.shareSummary(latest.text, origin);
      final after = await _read();
      if (!mounted) return;
      setState(() {
        _publish(after);
        if (copied && after?.text == latest.text) _copiedText = latest.text;
      });
    } on Object {
      if (mounted) setState(() => _error = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _l10n(context);
    final type = KitTheme.typeOf(context);
    final snapshot = _snapshot;
    final media = MediaQuery.of(context);
    final short = media.size.height < 700 || media.textScaler.scale(15) > 20;
    return SizedBox(
      height: media.size.height * (short ? 0.85 : 0.62),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KitSheetHeader(
            title: t.repaymentTitle,
            onBack: () => Navigator.pop(context),
            onDismiss: () => Navigator.pop(context),
          ),
          ColoredBox(
            color: type.colors.hairline,
            child: const SizedBox(height: 1),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_loading)
                  Text(t.loading)
                else if (snapshot == null)
                  Text(t.repaymentReminderUnavailable)
                else ...[
                  Text(t.repaymentRequestAmount, style: type.caption),
                  const SizedBox(height: 4),
                  Text(
                    t.repaymentRequestHeading(snapshot.amount, snapshot.name),
                    style: type.style(21, weight: 800),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    widget.created
                        ? t.requestRecordedNoBalanceChange
                        : t.repaymentReminderNotice,
                    style: type.caption,
                  ),
                  const SizedBox(height: 12),
                  Text(snapshot.text),
                  const SizedBox(height: 12),
                  KitTextControl(
                    t.repaymentCopyReminder,
                    secondary: true,
                    onTap: _busy ? null : () => _share(copy: true),
                  ),
                  if (_copiedText == snapshot.text)
                    Semantics(liveRegion: true, child: Text(t.reminderCopied)),
                  if (_error)
                    Text(t.settlementChangedError, style: type.caption),
                ],
              ],
            ),
          ),
          ColoredBox(
            color: type.colors.hairline,
            child: const SizedBox(height: 1),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                KitTextControl(
                  t.repaymentShareReminder,
                  primary: true,
                  onTap: _busy || snapshot == null
                      ? null
                      : () => _share(copy: false),
                ),
                const SizedBox(height: 8),
                KitTextControl(
                  t.repaymentBackToRecord,
                  secondary: true,
                  onTap: !widget.returnsToForm && snapshot == null
                      ? null
                      : () => Navigator.pop(
                          context,
                          widget.returnsToForm ? null : snapshot,
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
