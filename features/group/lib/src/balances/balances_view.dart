part of '../group_screen.dart';

extension _BalancesView on _GroupScreenState {
  Widget _balances(BuildContext context, _GroupData data, Pocket pocket) {
    final fiat = Pocket.fiat(data.created.defaultFiatCurrency);
    final satsStandard =
        data.created.accountingPolicy == AccountingPolicy.satsStandardAtT0;
    final projection = data.projection;
    final posted =
        projection.netBalancesByPocket[pocket] ?? const <MemberId, BigInt>{};
    final optimistic = _pendingTransfers.values.where(
      (pending) =>
          identical(pending.$1, projection) && pending.$2.pocket == pocket,
    );
    final balances = optimistic.isEmpty ? posted : Map.of(posted);
    for (final (_, transfer) in optimistic) {
      balances[transfer.debtorId] =
          (balances[transfer.debtorId] ?? BigInt.zero) + transfer.amount;
      balances[transfer.creditorId] =
          (balances[transfer.creditorId] ?? BigInt.zero) - transfer.amount;
    }
    final transfers = workspace.transfers(projection, pocket);
    final myBalance = balances[data.me] ?? BigInt.zero;
    final max = balances.values.fold(
      BigInt.zero,
      (max, value) => value.abs() > max ? value.abs() : max,
    );
    final members = projection.members.keys.toList()..sort();
    final provisional =
        satsStandard && projection.provisionalExpenses.isNotEmpty;
    final requests = projection.openSettlementRequests.values.where(
      (item) =>
          item.request.debtorId == data.me && item.request.pocket == pocket,
    );
    final settlements = projection.settlements.values.where(
      (item) => item.record.pocket == pocket,
    );
    final hasActivity =
        settlements.isNotEmpty ||
        projection.expenses.any(
          (item) => item.expense.pocket == pocket || satsStandard,
        );
    final t = _l10n(context);
    return ListView(
      key: const PageStorageKey('balances'),
      padding: const EdgeInsets.all(16),
      children: [
        KitPocketSelector(
          pockets: satsStandard
              ? [KitPocket.sats]
              : [kitPocket(fiat), KitPocket.sats],
          active: kitPocket(pocket),
          onChanged: (value) =>
              _balance.select(value.isSats ? Pocket.sats : fiat),
          onToggleBitcoinUnit: _settings.toggleBitcoinUnit,
        ),
        if (satsStandard) Text(t.satsStandardBanner),
        if (provisional) _note(t.provisionalRatesNotice),
        for (final item in requests)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(
                t.settlementRequestFrom(
                  _name(item.request.creditorId),
                  localizedAmountText(
                    kitAmount(item.remainingAmount, pocket),
                    _settings.state.bitcoinUnit,
                    t,
                  ),
                ),
              ),
            ),
          ),
        KitTotemSculpture(
          viewerId: data.me,
          personalHeadline: data.me == null
              ? null
              : myBalance > BigInt.zero
              ? t.owedToYou
              : myBalance < BigInt.zero
              ? t.youOwe
              : t.allBalanced,
          personalAmount: myBalance == BigInt.zero
              ? null
              : kitAmount(myBalance.abs(), pocket),
          balances: [
            for (final member in members)
              KitTotemBalance(
                id: member,
                name: _name(member),
                initials: _name(member).isEmpty
                    ? '?'
                    : String.fromCharCode(_name(member).runes.first)
                          .toUpperCase(),
                amount: kitAmount(
                  balances[member] ?? BigInt.zero,
                  pocket,
                  signed: true,
                ),
                extent: max == BigInt.zero
                    ? 0
                    : (balances[member] ?? BigInt.zero).toDouble() /
                          max.toDouble(),
              ),
          ],
          emptyGroup: max == BigInt.zero && transfers.isEmpty && !hasActivity,
          provisional: provisional,
          awaitingConfirmation: projection.contestedSettlements.isNotEmpty,
          onExplain: (member) =>
              unawaited(_whySheet(context, data, member, pocket)),
        ),
        for (final transfer in transfers)
          _transferCard(context, data, transfer),
        for (final item in settlements) _settlementTile(context, data, item),
      ],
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
          member: _name(member),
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
