part of '../group_screen.dart';

extension _BalancesView on _GroupScreenState {
  Widget _balances(BuildContext context, _GroupData data, Pocket pocket) {
    final fiat = Pocket.fiat(data.created.defaultFiatCurrency);
    final satsStandard =
        data.created.accountingPolicy == AccountingPolicy.satsStandardAtT0;
    final projection = data.projection;
    final balances =
        projection.netBalancesByPocket[pocket] ?? const <MemberId, BigInt>{};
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
        ),
        if (satsStandard) const Text('Étalon sats · T0'),
        if (provisional)
          _note(
            'Cours T0 provisoire : des dépenses ne sont pas encore comptabilisées.',
          ),
        for (final item in requests)
          _note(
            '${_name(item.request.creditorId)} te demande ${kitAmount(item.remainingAmount, pocket).plainText}.',
          ),
        KitTotemSculpture(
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
          emptyGroup: !projection.orderedOps.any(
            (op) =>
                op.payload is ExpenseAdded &&
                !projection.voidedOpIds.contains(op.opId),
          ),
          provisional: provisional,
          awaitingConfirmation: projection.contestedSettlements.isNotEmpty,
          onExplain: (member) =>
              unawaited(_whySheet(context, data, member, pocket)),
        ),
        for (final transfer in projection.simplifyPocketDebts(pocket))
          _transferCard(context, data, transfer),
        for (final item in projection.settlements.values)
          if (item.record.pocket == pocket)
            _settlementTile(context, data, item),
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
