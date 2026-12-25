part of '../group_screen.dart';

extension _ExpensesView on _GroupScreenState {
  Widget _expenses(
    BuildContext context,
    _GroupData data, {
    required bool hero,
  }) {
    final fiat = Pocket.fiat(data.created.defaultFiatCurrency);
    final selected = _expensesPocket ?? fiat;
    final balancePocket =
        data.created.accountingPolicy == AccountingPolicy.satsStandardAtT0
        ? Pocket.sats
        : selected;
    final balance =
        data.projection.netBalancesByPocket[balancePocket]?[data.me] ??
        BigInt.zero;
    final other = balancePocket == Pocket.sats ? fiat : Pocket.sats;
    final otherBalance =
        data.projection.netBalancesByPocket[other]?[data.me] ?? BigInt.zero;
    final requests = data.projection.openSettlementRequests.values
        .where((item) => item.request.debtorId == data.me)
        .length;
    final timeTravel = _timeTravel(data);
    final type = KitTheme.typeOf(context);
    final visible = [
      for (final op in data.projection.orderedOps.reversed)
        if (op.payload case final ExpenseAdded expense)
          if (!data.projection.voidedOpIds.contains(op.opId) &&
              expense.pocket == selected)
            (op, expense),
    ];
    String? previousDay;
    return ListView(
      key: PageStorageKey(hero ? 'expenses-mobile' : 'expenses-desktop'),
      padding: const EdgeInsets.all(16),
      children: [
        KitPocketSelector(
          pockets: [kitPocket(fiat), KitPocket.sats],
          active: kitPocket(selected),
          onChanged: (pocket) => _change(
            () => _expensesPocket = pocket.isSats ? Pocket.sats : fiat,
          ),
          durability: data.durability,
        ),
        if (!widget.readOnly && data.me == null && !data.lostClaim)
          KitTextControl(
            'Choisir ma place',
            onTap: () => unawaited(_claimSheet(context, data)),
          ),
        if (hero)
          KitPersonalBalance(
            eyebrow: balance > BigInt.zero
                ? 'On te doit'
                : balance < BigInt.zero
                ? 'Tu dois'
                : 'Ton solde',
            balance: kitAmount(balance, balancePocket, signed: true),
            otherPocketLabel: otherBalance > BigInt.zero
                ? 'On te doit aussi'
                : 'Tu dois aussi',
            otherPocket: otherBalance == BigInt.zero
                ? null
                : kitAmount(otherBalance.abs(), other),
            onOpenOtherPocket: otherBalance == BigInt.zero
                ? null
                : () {
                    _balance.select(other);
                    _change(() => _tab = KitTab.balances);
                  },
            pendingLabel: requests == 0
                ? null
                : '$requests demande${requests > 1 ? 's' : ''} à consulter',
            onReview: requests == 0
                ? null
                : () => _change(() => _tab = KitTab.balances),
          ),
        KitStaySummaryStrip(
          share: kitAmount(
            data.projection.stayShareByPocket[selected]?[data.me] ??
                BigInt.zero,
            selected,
          ),
          onOpenBreakdown: () => unawaited(_staySheet(context, data, selected)),
          timeTravel: timeTravel,
        ),
        if (visible.isEmpty) ...[
          Text(
            '${kitAmount(BigInt.zero, selected).plainText} · Aucune dépense',
          ),
          if (_canWrite)
            KitTextControl(
              '+ Première dépense',
              onTap: () => unawaited(_expenseSheet(context, data)),
            ),
          KitTextControl(
            'Inviter des amis',
            onTap: () => unawaited(_inviteSheet(context, data, selected)),
          ),
        ],
        for (final (op, expense) in visible) ...[
          if (_dayLabel(expense.occurredAtUtcMinute) != previousDay)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                previousDay = _dayLabel(expense.occurredAtUtcMinute),
                style: type.caption,
              ),
            ),
          KitExpenseListTile(
            title: _expenseLabel(data, op.opId),
            payer: _name(expense.payerId),
            amount: kitAmount(expense.amount, expense.pocket),
            kind: expense.kind,
            redacted: (data.ops[op.opId]?.redactedMask ?? 0) & 1 != 0,
            verification:
                expense.evidence?.verificationStatus ?? VerificationStatus.none,
            onTap: () => unawaited(_expenseDetail(context, data, op, expense)),
          ),
        ],
      ],
    );
  }

  String _dayLabel(int minute) {
    final day = DateTime.fromMillisecondsSinceEpoch(
      minute * 60000,
      isUtc: true,
    ).toLocal();
    final now = workspace.clock().toLocal();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    final date = DateTime(day.year, day.month, day.day);
    if (date == today) return 'Aujourd’hui';
    if (date == yesterday) return 'Hier';
    return '${day.day.toString().padLeft(2, '0')}/${day.month.toString().padLeft(2, '0')}/${day.year}';
  }

  String _expenseLabel(_GroupData data, OpId id) {
    final row = data.ops[id];
    if ((row?.redactedMask ?? 0) & 1 != 0) return '[Libellé purgé]';
    return row?.openings[CommitmentFieldId.label]?.value ??
        switch (row?.op.payload) {
          SettlementRecorded() => 'Règlement',
          ExpenseAdded(kind: ExpenseKind.advance) => 'Avance',
          ExpenseAdded(kind: ExpenseKind.refund) => 'Remboursement',
          _ => 'Dépense',
        };
  }

  KitTimeTravelCard? _timeTravel(_GroupData data) {
    final quote = _spot;
    if (quote == null || quote.finality != RateFinality.finalized) return null;
    final lines = data.projection
        .timeTravelSummary(quote)
        .where((line) => line.pocket != Pocket.sats)
        .toList();
    if (lines.isEmpty || lines.any((line) => line.savingsSats == null)) {
      return null;
    }
    final t0 = lines.fold(BigInt.zero, (total, item) => total + item.t0Sats!);
    final current = lines.fold(
      BigInt.zero,
      (total, item) => total + item.currentSats!,
    );
    return KitTimeTravelCard(
      frozen: kitAmount(t0, Pocket.sats),
      current: kitAmount(current, Pocket.sats),
      delta:
          '${kitAmount(t0 - current, Pocket.sats, signed: true).plainText} d’écart',
    );
  }

  Future<void> _staySheet(
    BuildContext context,
    _GroupData data,
    Pocket pocket,
  ) async {
    final shares =
        data.projection.stayShareByPocket[pocket] ?? const <MemberId, BigInt>{};
    final total = shares.values.fold(BigInt.zero, (sum, part) => sum + part);
    final advanced = data.projection.orderedOps.fold(BigInt.zero, (sum, op) {
      if (data.projection.voidedOpIds.contains(op.opId)) return sum;
      if (op.payload
          case ExpenseAdded(
            :final payerId,
            :final amount,
            :final kind,
            pocket: final paid,
          )
          when payerId == data.me && paid == pocket) {
        return switch (kind) {
          ExpenseKind.expense => sum + amount,
          ExpenseKind.refund => sum - amount,
          ExpenseKind.advance => sum,
        };
      }
      return sum;
    });
    await _listSheet<void>(
      context,
      'Ta part du séjour',
      (_) => [
        Text(
          'Ta part consommée · ${kitAmount(shares[data.me] ?? BigInt.zero, pocket).plainText}',
        ),
        Text('Ce que tu as avancé · ${kitAmount(advanced, pocket).plainText}'),
        Text('Total du groupe · ${kitAmount(total, pocket).plainText}'),
      ],
    );
  }

  Future<void> _expenseSheet(BuildContext context, _GroupData data) async {
    final member = data.me;
    if (member == null) return;
    final cubit = ExpensesCubit(
      workspace,
      data.local.groupId,
      fiat: data.created.defaultFiatCurrency,
      pocket: _expensesPocket!,
      payer: member,
      members: data.projection.members,
    );
    try {
      final pocket = await _sheet<Pocket>(
        context,
        (sheet) => _ExpenseForm(
          cubit: cubit,
          names: data.names,
          pick: (context, heading, members) => _listSheet<MemberId>(
            context,
            heading,
            (picker) => [
              for (final id in members)
                KitTextControl(
                  _name(id),
                  onTap: () => Navigator.pop(picker, id),
                ),
            ],
          ),
          paste: () => _pasteOrPrompt(sheet, 'Facture Lightning BOLT11'),
        ),
      );
      if (pocket != null) {
        _change(() => _expensesPocket = pocket);
        unawaited(_backfill());
      }
    } finally {
      await cubit.close();
    }
  }

  Future<void> _expenseDetail(
    BuildContext context,
    _GroupData data,
    SignedLedgerOp op,
    ExpenseAdded expense,
  ) async {
    final row = data.ops[op.opId]!;
    String? chainUrl;
    if (expense.evidence case CommittedRefEvidence(
      fieldId: CommitmentFieldId.onChainRef,
      :final network,
    )) {
      if (row.openings[CommitmentFieldId.onChainRef] case final opening?) {
        final ref = onChain(opening.value);
        chainUrl = OnChainEvidence(
          network: network!,
          txid: ref.txid,
          vout: ref.vout,
        ).explorerUri().toString();
      }
    }
    final myKey = await workspace.authorPublicKey(data.local.groupId);
    if (!context.mounted) return;
    final mayEdit = _canWrite && op.authorXOnlyPubkeyHex == myKey;
    final action = await _listSheet<Object>(
      context,
      _expenseLabel(data, op.opId),
      (sheet) => [
        Text(
          '${_name(expense.payerId)} · ${kitAmount(expense.amount, expense.pocket).plainText}',
        ),
        Text('Date : ${_dayLabel(expense.occurredAtUtcMinute)}'),
        Text(
          'Participants : ${expense.participants.map((share) => _name(share.memberId)).join(', ')}',
        ),
        Text(
          verificationLabel(
            expense.evidence?.verificationStatus ?? VerificationStatus.none,
          ),
        ),
        if (chainUrl != null)
          KitTextControl(
            'Copier le lien mempool.space',
            onTap: () => Navigator.pop(sheet, chainUrl),
          ),
        if (mayEdit)
          KitTextControl(
            'Annuler la dépense',
            onTap: () => Navigator.pop(sheet, const OpVoidedIntent()),
          ),
        if (mayEdit)
          for (final field in op.commitments.keys)
            if (row.openings.containsKey(field))
              KitTextControl(
                field == CommitmentFieldId.label
                    ? 'Purger le libellé'
                    : 'Purger la réf.',
                onTap: () => Navigator.pop(sheet, field),
              ),
      ],
    );
    switch (action) {
      case OpVoidedIntent():
        await _act(() async {
          await workspace.append(
            data.local.groupId,
            OpVoided(targetOpId: op.opId),
          );
        }, done: 'Dépense annulée.');
      case final CommitmentFieldId field:
        await _act(() async {
          await workspace.append(
            data.local.groupId,
            EvidenceRedacted(targetOpId: op.opId, fieldId: field),
          );
        }, done: 'Détail purgé.');
      case final String url:
        await _act(() => io.copy(url), done: 'Lien copié.');
    }
  }
}

class OpVoidedIntent {
  const OpVoidedIntent();
}

class _ExpenseForm extends StatefulWidget {
  const _ExpenseForm({
    required this.cubit,
    required this.names,
    required this.pick,
    required this.paste,
  });
  final ExpensesCubit cubit;
  final Map<MemberId, String> names;
  final Future<MemberId?> Function(BuildContext, String, Iterable<MemberId>)
  pick;
  final Future<String?> Function() paste;

  @override
  State<_ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends State<_ExpenseForm> {
  final _label = TextEditingController();

  @override
  void initState() {
    super.initState();
    unawaited(widget.cubit.refreshQuote());
  }

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<ExpensesCubit, ExpenseDraft>(
        bloc: widget.cubit,
        builder: (context, draft) {
          final cubit = widget.cubit;
          final keys = cubit.defaults.keys;
          String name(MemberId id) => widget.names[id] ?? id.value;
          final beneficiary = draft.weights.keys
              .where((id) => (draft.weights[id] ?? 0) > 0)
              .firstOrNull;
          return KitKineticKeypadSheet(
            amount: KitAmount.draft(draft.digits, kitPocket(draft.pocket)),
            titleController: _label,
            kind: draft.kind,
            onKindChanged: cubit.setKind,
            onDigitsChanged: cubit.setDigits,
            onDismiss: () => Navigator.pop(context),
            onPocket: () {
              cubit.togglePocket();
              unawaited(cubit.refreshQuote());
            },
            onPasteBolt11: () async {
              final text = await widget.paste();
              if (!mounted || text == null) return;
              final memo = await cubit.pasteInvoice(text);
              if (mounted && memo != null && _label.text.isEmpty) {
                _label.text = memo;
              }
            },
            payer: name(draft.payer),
            beneficiary: beneficiary == null ? null : name(beneficiary),
            onPayer: () async {
              final payer = await widget.pick(context, 'Qui a payé ?', keys);
              if (mounted && payer != null) cubit.setPayer(payer);
            },
            onBeneficiary: () async {
              final member = await widget.pick(
                context,
                'Qui a reçu ?',
                keys.where((id) => id != draft.payer),
              );
              if (mounted && member != null) cubit.setWeight(member, 1);
            },
            participants: [
              for (final id in keys)
                KitSplitParticipant(
                  id: id,
                  name: name(id),
                  weight: draft.weights[id] ?? 0,
                  defaultWeight: cubit.defaults[id]!,
                ),
            ],
            onWeightChanged: cubit.setWeight,
            onResetWeights: cubit.resetWeights,
            onClearWeights: cubit.clearWeights,
            frozenEquivalent: switch (cubit.equivalent) {
              (sats: final BigInt sats, finalized: true) => kitAmount(
                sats,
                Pocket.sats,
              ),
              _ => null,
            },
            provisionalOffline:
                draft.pocket != Pocket.sats &&
                draft.checkedQuote &&
                draft.quote?.finality != RateFinality.finalized,
            rateLabel:
                draft.message ??
                (draft.pocket == Pocket.sats
                    ? null
                    : draft.quote?.finality == RateFinality.finalized
                    ? 'Cours T0 figé'
                    : draft.checkedQuote
                    ? null
                    : 'Recherche du cours T0…'),
            onSubmit: cubit.canSave
                ? () async {
                    final result = await cubit.save(_label.text);
                    if (context.mounted && result != null) {
                      Navigator.pop(
                        context,
                        (result.payload as ExpenseAdded).pocket,
                      );
                    }
                  }
                : null,
          );
        },
      );
}
