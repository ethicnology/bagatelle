part of '../group_screen.dart';

extension _BalancesView on _GroupScreenState {
  Widget _balances(BuildContext context, _GroupData data, Pocket pocket) {
    final fiat = Pocket.fiat(data.created.defaultFiatCurrency);
    final satsStandard =
        data.created.accountingPolicy == AccountingPolicy.satsStandardAtT0;
    final fiatBlocked = satsStandard && pocket != Pocket.sats;
    final projection = data.projection;
    final posted =
        projection.netBalancesByPocket[pocket] ?? const <MemberId, BigInt>{};
    final preview = workspace.repaymentPreview(data.local.groupId, projection);
    final optimistic = preview != null && preview.pocket == pocket;
    final balances = optimistic ? preview.balances : posted;
    final transfers = optimistic
        ? preview.transfers
        : workspace.transfers(projection, pocket);
    final myBalance = balances[data.me] ?? BigInt.zero;
    final maximum = balances.values.fold(
      BigInt.zero,
      (max, value) => value.abs() > max ? value.abs() : max,
    );
    final members = projection.members.keys.toList()..sort();
    final provisional =
        satsStandard && projection.provisionalExpenses.isNotEmpty;
    final ratePending = _awaitingRate(data).isNotEmpty;
    final waiting =
        provisional &&
        (fiatBlocked ||
            (posted.values.every((amount) => amount == BigInt.zero)));
    final openRequests = workspace.offeredRequests(projection, preview);
    final requests = openRequests.values.where(
      (item) =>
          item.request.debtorId == data.me && item.request.pocket == pocket,
    );
    final outgoing = openRequests.values
        .where(
          (item) =>
              item.request.creditorId == data.me &&
              item.request.pocket == pocket,
        )
        .toList();
    final settlements = projection.settlements.values
        .where((item) => item.record.pocket == pocket)
        .toList();
    final actionableSettlements = settlements.where(
      (item) =>
          _canQuickConfirm(data, item) ||
          (item.contestReasonCode != null &&
              (item.record.payerId == data.me ||
                  item.record.payeeId == data.me)),
    );
    final history = settlements.reversed;
    // At zero the receipt status replaces the settled-up message. With active
    // debts it belongs in the individual receipt, not under the Totem.
    final awaitingConfirmation =
        maximum == BigInt.zero && settlements.any(_isSettlementPending);
    final hasActivity =
        settlements.isNotEmpty ||
        projection.expenses.any(
          (item) => item.expense.pocket == pocket || satsStandard,
        );
    final t = _l10n(context);
    final type = KitTheme.typeOf(context);
    final strings = KitTheme.stringsOf(context);
    final prioritize =
        MediaQuery.textScalerOf(context).scale(15) > 19.5 ||
        MediaQuery.sizeOf(context).height <= 700;
    bool personal(SuggestedTransfer transfer) =>
        transfer.debtorId == data.me || transfer.creditorId == data.me;
    final own = transfers.where(personal);
    final others = transfers.where((transfer) => !personal(transfer)).toList();
    final repayments = [
      if (own.isNotEmpty || actionableSettlements.isNotEmpty)
        Text(
          t.repayments,
          style: type.style(12, weight: 700, color: type.colors.secondary),
        ),
      for (final transfer in own) _transferRow(context, data, transfer),
      for (final item in actionableSettlements)
        _settlementTile(context, data, item),
    ];
    return KitEdgeFade(
      child: ListView(
        key: const PageStorageKey('balances'),
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          _pocketSelector(context, fiat, pocket, KitTab.balances),
          const SizedBox(height: 8),
          if (ratePending && !fiatBlocked)
            KitStatusLine(t.rateUnavailable, detail: t.pendingRateExplanation),
          if (pocket == Pocket.sats) _satsHint(context),
          KitPersonalBalance(
            status: waiting
                ? (ratePending
                      ? t.balanceWaitingForRate
                      : strings.provisionalBalances)
                : fiatBlocked
                ? t.bitcoinRepayments
                : null,
            eyebrow: data.me == null || waiting || fiatBlocked || !hasActivity
                ? null
                : myBalance.isNegative
                ? t.youOwe
                : myBalance == BigInt.zero
                ? t.yourBalance
                : t.owedToYou,
            balance: data.me == null || waiting || fiatBlocked || !hasActivity
                ? null
                : kitAmount(myBalance.abs(), pocket),
            onTapBalance: pocket == Pocket.sats
                ? _settings.toggleBitcoinUnit
                : null,
          ),
          if (fiatBlocked) ...[
            const SizedBox(height: 8),
            Text(t.bitcoinOnlyRepayments, style: type.caption),
            const SizedBox(height: 8),
            KitTextControl(
              t.openBitcoinBalances,
              secondary: true,
              onTap: () => _selectPocket(Pocket.sats),
            ),
            if (ratePending)
              KitStatusLine(
                t.rateUnavailable,
                detail: t.pendingRateExplanation,
              ),
          ] else ...[
            if (pocket == Pocket.sats &&
                (data.me == null || waiting || !hasActivity))
              KitTextControl(
                '',
                label: t.bitcoinUnitValue(
                  _settings.state.bitcoinUnit == BitcoinUnit.btc
                      ? 'BTC'
                      : 'sats',
                ),
                pocket: KitPocket.sats,
                padding: EdgeInsets.zero,
                alignment: Alignment.centerLeft,
                onTap: _settings.toggleBitcoinUnit,
              ),
            for (final item in requests)
              _incomingRepaymentChoice(context, data, item, transfers),
            for (final item in outgoing)
              if (outgoing
                      .where(
                        (other) =>
                            other.request.debtorId == item.request.debtorId,
                      )
                      .length >
                  1)
                KitTextControl(
                  t.repaymentRequestHeading(
                    _settlementAmountText(
                      item.remainingAmount,
                      pocket,
                      _settings.state.bitcoinUnit,
                      t,
                    ),
                    _name(item.request.debtorId),
                  ),
                  alignment: Alignment.centerLeft,
                  onTap: () => _openRepaymentRequest(
                    context,
                    data,
                    SuggestedTransfer(
                      creditorId: item.request.creditorId,
                      debtorId: item.request.debtorId,
                      pocket: pocket,
                      amount: item.remainingAmount,
                    ),
                    request: item,
                  ),
                ),
            if (prioritize) ...repayments,
            if (optimistic)
              Text(t.recordingBalancePreview, style: type.caption),
            if (waiting && awaitingConfirmation)
              Text(strings.awaitingConfirmation, style: type.caption),
            if (!waiting)
              KitTotemSculpture(
                key: ValueKey(pocket),
                compact: true,
                viewerId: data.me,
                balances: [
                  for (final member in members)
                    KitTotemBalance(
                      id: member,
                      name: _memberLabel(data, member),
                      initials: _memberInitial(data, member),
                      amount: kitAmount(
                        balances[member] ?? BigInt.zero,
                        pocket,
                        signed: true,
                      ),
                      extent: _totemExtent(
                        balances[member] ?? BigInt.zero,
                        maximum,
                      ),
                    ),
                ],
                emptyGroup:
                    maximum == BigInt.zero && transfers.isEmpty && !hasActivity,
                provisional: provisional,
                awaitingConfirmation: awaitingConfirmation,
                preview: optimistic,
                onExplain: (member) =>
                    unawaited(_whySheet(context, data, member, pocket)),
              ),
            if (data.me case final member? when hasActivity && !waiting)
              KitTextControl(
                strings.whyThisAmount,
                trailing: const KitNextIcon(),
                trailingAtEnd: true,
                weight: 700,
                alignment: Alignment.centerLeft,
                padding: EdgeInsets.zero,
                onTap: () =>
                    unawaited(_whySheet(context, data, member, pocket)),
              ),
            if (!prioritize) ...repayments,
            if (others.isNotEmpty)
              _BalancesDisclosure(
                key: ValueKey(('others', pocket)),
                label: (_) => t.otherSettlements(others.length),
                children: [
                  for (final transfer in others)
                    _transferRow(context, data, transfer),
                ],
              ),
            if (history.isNotEmpty)
              _BalancesDisclosure(
                key: ValueKey(('history', pocket)),
                label: (expanded) => expanded
                    ? t.hideSettlementHistory(history.length)
                    : t.showSettlementHistory(history.length),
                children: [
                  for (final item in history)
                    _settlementTile(context, data, item, quickActions: false),
                ],
              ),
          ],
        ],
      ),
    );
  }

  bool _isSettlementPending(ProjectedSettlement item) =>
      item.verificationStatus != VerificationStatus.payeeConfirmed &&
      item.isPosted;

  // Normalize geometry without converting an unbounded monetary value to a
  // floating-point number. A non-zero posted amount remains distinguishable.
  double _totemExtent(BigInt amount, BigInt maximum) {
    if (amount == BigInt.zero || maximum == BigInt.zero) return 0;
    final scaled = (amount.abs() * BigInt.from(10000) ~/ maximum).toInt();
    return amount.sign * (scaled == 0 ? .0001 : scaled / 10000);
  }

  Widget _transferRow(
    BuildContext context,
    _GroupData data,
    SuggestedTransfer transfer,
  ) {
    final t = _l10n(context);
    final (title, other) = switch ((
      transfer.debtorId == data.me,
      transfer.creditorId == data.me,
    )) {
      (true, _) => (
        t.oweToMember(_name(transfer.creditorId)),
        transfer.creditorId,
      ),
      (_, true) => (
        t.memberOwesYou(_name(transfer.debtorId)),
        transfer.debtorId,
      ),
      _ => (
        '${_name(transfer.debtorId)} → ${_name(transfer.creditorId)}',
        transfer.debtorId,
      ),
    };
    return KitAmountRow(
      title: title,
      label: _spokenTransfer(context, data, transfer),
      leading: _memberMark(data, other),
      amount: kitAmount(transfer.amount, transfer.pocket),
      minHeight: 52,
      chevron: true,
      onTap: () => unawaited(
        _listSheet<void>(
          context,
          title,
          (sheet) => [
            _transferCard(
              context,
              data,
              transfer,
              dismiss: () => Navigator.pop(sheet),
              isOpen: () =>
                  sheet.mounted && ModalRoute.of(sheet)?.isCurrent == true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _incomingRepaymentChoice(
    BuildContext context,
    _GroupData data,
    OpenSettlementRequest request,
    List<SuggestedTransfer> transfers,
  ) {
    final transfer = transfers
        .where(
          (item) =>
              item.debtorId == request.request.debtorId &&
              item.creditorId == request.request.creditorId,
        )
        .firstOrNull;
    return _repaymentChoiceRow(
      context,
      data,
      request,
      _canWrite && transfer != null
          ? () async {
              final choice = SettlementExpectation(
                transfer: transfer,
                owed: transfer.amount,
                request: request,
              );
              if (!await _reviewRequestChoice(context, data, choice) ||
                  !context.mounted) {
                return;
              }
              await _recordSheet(
                context,
                data,
                choice,
                initialAmount: request.remainingAmount < transfer.amount
                    ? request.remainingAmount
                    : null,
              );
            }
          : null,
    );
  }

  Future<void> _whySheet(
    BuildContext context,
    _GroupData data,
    MemberId member,
    Pocket pocket,
  ) async {
    final lines = _balance.explain(data.projection, member);
    final amount =
        data.projection.netBalancesByPocket[pocket]?[member] ?? BigInt.zero;
    await _sheet<void>(
      context,
      (sheet) => SizedBox(
        height: MediaQuery.sizeOf(sheet).height * 0.75,
        child: KitWhyAmountSheet(
          member: _memberLabel(data, member),
          balance: kitAmount(amount, pocket, signed: true),
          lines: [
            for (final line in lines)
              KitBreakdownLine(
                _expenseLabel(data, line.opId),
                kitAmount(line.amount, pocket, signed: true),
              ),
          ],
          onDismiss: () => Navigator.pop(sheet),
        ),
      ),
    );
  }
}

class _BalancesDisclosure extends StatefulWidget {
  const _BalancesDisclosure({
    super.key,
    required this.label,
    required this.children,
  });
  final String Function(bool expanded) label;
  final List<Widget> children;

  @override
  State<_BalancesDisclosure> createState() => _BalancesDisclosureState();
}

class _BalancesDisclosureState extends State<_BalancesDisclosure> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      KitDisclosureControl(
        widget.label(_expanded),
        expanded: _expanded,
        onTap: () => setState(() => _expanded = !_expanded),
      ),
      if (_expanded) ...widget.children,
    ],
  );
}
