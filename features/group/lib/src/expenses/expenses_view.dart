part of '../group_screen.dart';

KitCategoryKind _kitCategory(ExpenseCategory category) =>
    KitCategoryKind.values.byName(category.name);

String _percentageDigits(int points, {bool trimZeros = false}) {
  final fraction = points % 100;
  final whole = points ~/ 100;
  if (trimZeros && fraction == 0) return '$whole';
  if (trimZeros && fraction % 10 == 0) return '$whole,${fraction ~/ 10}';
  return '$whole,${fraction.toString().padLeft(2, '0')}';
}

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
    final query = _search.text.trim().toLowerCase();
    final visible = workspace.expenses(data.projection).where((item) {
      final expense = item.expense;
      final member = _filterMember;
      return expense.pocket == selected &&
          (_filterCategory == null ||
              _filterCategory == _kitCategory(item.category)) &&
          (member == null ||
              expense.payerId == member ||
              expense.participants.any((share) => share.memberId == member)) &&
          (query.isEmpty ||
              _expenseLabel(
                data,
                item.effectiveOpId,
              ).toLowerCase().contains(query) ||
              _name(expense.payerId).toLowerCase().contains(query));
    }).toList();
    final shares = workspace.stayShares(data.projection, selected);
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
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
            'Qui êtes-vous ?',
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
          share: kitAmount(shares[data.me] ?? BigInt.zero, selected),
          groupTotal: kitAmount(
            shares.values.fold(BigInt.zero, (a, b) => a + b),
            selected,
          ),
          onOpenBreakdown: () => unawaited(_staySheet(context, data, selected)),
          timeTravel: timeTravel,
        ),
        KitExpenseFilterBar(
          searchController: _search,
          onSearchChanged: (_) => _change(() {}),
          participants: [
            for (final id in data.projection.members.keys)
              (id: id, name: _name(id)),
          ],
          selectedParticipant: _filterMember,
          onParticipantSelected: (value) =>
              _change(() => _filterMember = value),
          selectedCategory: _filterCategory,
          onCategorySelected: (value) => _change(() => _filterCategory = value),
          onClearCategory: () => _change(() => _filterCategory = null),
        ),
        if (visible.isEmpty) ...[
          Text(
            query.isNotEmpty || _filterMember != null || _filterCategory != null
                ? 'Aucun résultat'
                : 'Aucune dépense',
          ),
          if (_canWrite && data.projection.expenses.isEmpty)
            KitTextControl(
              '+ Première dépense',
              onTap: () => unawaited(_expenseSheet(context, data)),
            ),
          KitTextControl(
            'Inviter des amis',
            onTap: () => unawaited(_inviteSheet(context, data, selected)),
          ),
        ],
      ],
    );
    return ListView.builder(
      key: PageStorageKey(hero ? 'expenses-mobile' : 'expenses-desktop'),
      padding: const EdgeInsets.all(16),
      itemCount: visible.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) return header;
        final item = visible[index - 1];
        final expense = item.expense;
        final date = _dayLabel(expense.occurredAtUtcMinute);
        return Column(
          key: ValueKey(item.rootOpId),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (index == 1 ||
                date !=
                    _dayLabel(visible[index - 2].expense.occurredAtUtcMinute))
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(date, style: type.caption),
              ),
            KitExpenseListTile(
              title: _expenseLabel(data, item.effectiveOpId),
              payer: _name(expense.payerId),
              amount: kitAmount(expense.amount, expense.pocket),
              kind: expense.kind,
              categoryKind: _kitCategory(expense.category),
              redacted:
                  (data.ops[item.effectiveOpId]?.redactedMask ?? 0) & 1 != 0,
              verification:
                  expense.evidence?.verificationStatus ??
                  VerificationStatus.none,
              onTap: () => unawaited(_expenseDetail(context, data, item)),
            ),
          ],
        );
      },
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
          ExpenseRevision(kind: ExpenseKind.advance) => 'Avance',
          ExpenseRevision(kind: ExpenseKind.refund) => 'Remboursement',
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
    final shares = workspace.stayShares(data.projection, pocket);
    final total = shares.values.fold(BigInt.zero, (sum, part) => sum + part);
    final advanced = data.projection.expenses.fold(BigInt.zero, (sum, item) {
      if (item.expense
          case ExpenseRevision(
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

  Future<void> _expenseSheet(
    BuildContext context,
    _GroupData data, {
    ProjectedExpense? editing,
    ProjectedExpense? duplicate,
  }) async {
    final member = data.me;
    if (member == null) return;
    final cubit = ExpensesCubit(
      workspace,
      data.local.groupId,
      fiat: data.created.defaultFiatCurrency,
      pocket: _expensesPocket!,
      payer: member,
      members: data.projection.members,
      editing: editing,
      duplicate: duplicate,
      policy: data.created.accountingPolicy,
      projection: data.projection,
      authorPublicKey: data.projection.members[member]?.authorXOnlyPubkeyHex,
      evidenceOpenings: editing == null
          ? const {}
          : data.ops[editing.effectiveOpId]?.openings ?? const {},
    );
    final sourceRow = data.ops[(editing ?? duplicate)?.effectiveOpId];
    try {
      final pocket = await _sheet<Pocket>(
        context,
        (sheet) => _ExpenseForm(
          cubit: cubit,
          names: Map.of(data.names),
          initialLabel:
              sourceRow?.openings[CommitmentFieldId.label]?.value ?? '',
          dateLabel: _dayLabel,
          pickDate: _pickExpenseDate,
          addParticipant: (context) => _textSheet(
            context,
            'Ajouter un participant',
            'Prénom',
            'Ajouter',
          ),
          pick: (context, heading, members) => _listSheet<MemberId>(
            context,
            heading,
            (picker) => [
              for (final id in members)
                KitTextControl(
                  _data?.names[id] ?? _name(id),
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

  Future<int?> _pickExpenseDate(BuildContext context, int current) async {
    final now = workspace.clock().toLocal();
    final selected = await _listSheet<int>(
      context,
      'Date de la dépense',
      (sheet) => [
        for (final (index, label) in [
          'Aujourd’hui',
          'Hier',
          'Avant-hier',
        ].indexed)
          KitTextControl(label, onTap: () => Navigator.pop(sheet, index)),
        KitTextControl(
          'Choisir une autre date',
          onTap: () => Navigator.pop(sheet, 3),
        ),
      ],
    );
    if (selected == null || !context.mounted) return null;
    if (selected == 0) return workspace.nowMinute;
    if (selected < 3) {
      return CoarseHlc.utcMinute(
        DateTime(now.year, now.month, now.day - selected, 12).toUtc(),
      );
    }
    final text = await _sheet<String>(
      context,
      (_) => _TextForm(
        heading: 'Date personnalisée',
        label: 'JJ/MM/AAAA',
        action: 'Choisir',
        autofocus: true,
        validate: (text) => _parseExpenseDate(text) == null
            ? 'Saisis une date valide (JJ/MM/AAAA).'
            : null,
      ),
    );
    return text == null ? null : _parseExpenseDate(text);
  }

  int? _parseExpenseDate(String text) {
    final match = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(text);
    if (match == null) return null;
    final day = int.parse(match[1]!);
    final month = int.parse(match[2]!);
    final year = int.parse(match[3]!);
    final date = DateTime(year, month, day, 12);
    return year >= 1971 &&
            date.month == month &&
            date.day == day &&
            !date.isAfter(
              DateTime(
                workspace.clock().year,
                workspace.clock().month,
                workspace.clock().day,
                23,
                59,
              ),
            )
        ? CoarseHlc.utcMinute(date.toUtc())
        : null;
  }

  Future<void> _expenseDetail(
    BuildContext context,
    _GroupData data,
    ProjectedExpense item,
  ) async {
    final op = item.op;
    final expense = item.expense;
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
    final myKey = data.projection.members[data.me]?.authorXOnlyPubkeyHex;
    final mayDelete =
        _canWrite &&
        (item.createdByMemberId == data.me ||
            item.lastEditedByMemberId == data.me ||
            expense.payerId == data.me);
    final mayRedact = _canWrite && op.authorXOnlyPubkeyHex == myKey;
    final converted =
        data.created.accountingPolicy == AccountingPolicy.satsStandardAtT0 &&
        expense.pocket != Pocket.sats &&
        item.t0Rate?.finality == RateFinality.finalized &&
        !data.projection.provisionalExpenses.any(
          (op) => op.opId == item.effectiveOpId,
        );
    final sharePocket = converted ? Pocket.sats : expense.pocket;
    final shares = SplitCalculator.previewMemberAmounts(
      allocationScopeId: item.effectiveOpId.toHex(),
      totalAmount: expense.amount,
      participants: expense.participants,
      expensePocket: expense.pocket,
      t0Rate: item.t0Rate,
      policy: converted
          ? data.created.accountingPolicy
          : AccountingPolicy.twoPocketFiatPreserved,
    );
    final action = await _listSheet<Object>(
      context,
      _expenseLabel(data, op.opId),
      (sheet) => [
        Text(
          '${_name(expense.payerId)} · ${kitAmount(expense.amount, expense.pocket).plainText}',
        ),
        Text('Date : ${_dayLabel(expense.occurredAtUtcMinute)}'),
        Text('Catégorie : ${_kitCategory(expense.category).label}'),
        if (item.lastEditedByMemberId case final editor?)
          Text('Modifié par ${_name(editor)}'),
        const Text('Répartition'),
        for (final entry in shares.entries)
          Row(
            children: [
              Expanded(child: Text(_name(entry.key))),
              Text(kitAmount(entry.value, sharePocket).plainText),
            ],
          ),
        if (expense.evidence case final evidence?)
          Text(verificationLabel(evidence.verificationStatus)),
        if (_canWrite) ...[
          KitTextControl(
            'Modifier',
            primary: true,
            onTap: () => Navigator.pop(sheet, 'edit'),
          ),
          KitTextControl(
            'Dupliquer',
            onTap: () => Navigator.pop(sheet, 'duplicate'),
          ),
        ],
        if (chainUrl != null)
          KitTextControl(
            'Copier le lien mempool.space',
            onTap: () => Navigator.pop(sheet, chainUrl),
          ),
        if (mayDelete)
          KitTextControl(
            'Supprimer',
            onTap: () => Navigator.pop(sheet, const OpVoidedIntent()),
          ),
        if (mayRedact)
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
    if (!context.mounted) return;
    switch (action) {
      case 'edit':
        await _expenseSheet(context, _data ?? data, editing: item);
      case 'duplicate':
        await _expenseSheet(context, _data ?? data, duplicate: item);
      case OpVoidedIntent():
        final confirmed = await _listSheet<bool>(
          context,
          'Supprimer cette dépense ?',
          (sheet) => [
            const Text('Cette action retire la dépense des soldes du groupe.'),
            KitTextControl(
              'Supprimer la dépense',
              primary: true,
              onTap: () => Navigator.pop(sheet, true),
            ),
          ],
        );
        if (confirmed != true) return;
        await _act(() async {
          await workspace.append(
            data.local.groupId,
            OpVoided(targetOpId: item.rootOpId),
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
    required this.initialLabel,
    required this.dateLabel,
    required this.pickDate,
    required this.addParticipant,
  });
  final ExpensesCubit cubit;
  final Map<MemberId, String> names;
  final Future<MemberId?> Function(BuildContext, String, Iterable<MemberId>)
  pick;
  final Future<String?> Function() paste;
  final String initialLabel;
  final String Function(int) dateLabel;
  final Future<int?> Function(BuildContext, int) pickDate;
  final Future<String?> Function(BuildContext) addParticipant;

  @override
  State<_ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends State<_ExpenseForm> {
  late final _label = TextEditingController(text: widget.initialLabel);
  final _exact = <MemberId, TextEditingController>{};
  final _percentages = <MemberId, TextEditingController>{};
  bool _adding = false;

  @override
  void initState() {
    super.initState();
    _label.addListener(_updateLabel);
    _updateLabel();
    unawaited(widget.cubit.refreshQuote());
  }

  void _updateLabel() => unawaited(widget.cubit.updateLabel(_label.text));

  @override
  void dispose() {
    _label.dispose();
    for (final controller in [..._exact.values, ..._percentages.values]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<ExpensesCubit, ExpenseDraft>(
    bloc: widget.cubit,
    builder: (context, draft) {
      final cubit = widget.cubit;
      final keys = cubit.defaults.keys;
      String name(MemberId id) => widget.names[id] ?? id.value;
      final beneficiary = cubit.beneficiary;
      final preview = cubit.preview;
      final remaining = cubit.remaining;
      final percentages = cubit.percentages;
      final percentageMode = draft.mode == SplitMode.percentages;
      final points = percentages.values.fold(
        0,
        (sum, value) => sum + (value ?? 0),
      );
      return KitKineticKeypadSheet(
        amount: KitAmount.draft(draft.digits, kitPocket(draft.pocket)),
        titleController: _label,
        kind: draft.kind,
        isEditing: cubit.editing != null,
        submitLabel: cubit.editing == null ? 'Ajouter' : 'Enregistrer',
        category: _kitCategory(draft.category),
        onCategoryChanged: (value) =>
            cubit.setCategory(ExpenseCategory.values.byName(value.name)),
        dateLabel: widget.dateLabel(draft.time),
        onPickDate: () async {
          final minute = await widget.pickDate(context, draft.time);
          if (!mounted || minute == null) return;
          cubit.setTime(minute);
          unawaited(cubit.refreshQuote());
        },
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
          if (mounted && member != null) cubit.setBeneficiary(member);
        },
        participants: [
          for (final id in keys)
            KitSplitParticipant(
              id: id,
              name: name(id),
              weight:
                  (percentageMode ? percentages[id] : draft.weights[id]) ?? 0,
              defaultWeight: cubit.defaults[id]!,
            ),
        ],
        onWeightChanged: cubit.setWeight,
        splitMode: KitSplitMode.values.byName(draft.mode.name),
        onSplitModeChanged: (value) =>
            cubit.setMode(SplitMode.values.byName(value.name)),
        participantShares: {
          for (final id in keys)
            id: kitAmount(
              preview?.amounts[id] ?? BigInt.zero,
              preview?.pocket ?? draft.pocket,
            ),
        },
        exactAmountControllers: {
          for (final id in keys)
            id: _exact.putIfAbsent(
              id,
              () => TextEditingController(text: draft.exact[id]),
            ),
        },
        onExactAmountChanged: cubit.setExact,
        remainingAmount: remaining == null
            ? null
            : kitAmount(remaining, draft.pocket),
        remainingIsZero: remaining == BigInt.zero,
        percentageControllers: {
          for (final id in keys)
            id: _percentages.putIfAbsent(
              id,
              () => TextEditingController(text: draft.percentages[id]),
            ),
        },
        onPercentageChanged: cubit.setPercentage,
        participantPercentageDigits: {
          for (final entry in percentages.entries)
            if (entry.value case final value?)
              entry.key: _percentageDigits(value, trimZeros: true),
        },
        totalPercentageLabel: 'Total : ${_percentageDigits(points)} %',
        percentageIsComplete:
            points == 10000 && !percentages.containsValue(null),
        onAddParticipant: () async {
          if (_adding) return;
          _adding = true;
          try {
            final name = await widget.addParticipant(context);
            if (!mounted || name == null) return;
            final id = await cubit.addParticipant(name);
            if (mounted) setState(() => widget.names[id] = name);
          } on Object {
            if (mounted) cubit.participantError();
          } finally {
            _adding = false;
          }
        },
        onResetWeights: percentageMode ? null : cubit.resetWeights,
        onClearWeights: percentageMode ? null : cubit.clearWeights,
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
        busy: draft.saving,
        submitError: cubit.canSave
            ? null
            : 'Vérifie le montant et la répartition.',
        onSubmit: () async {
          final result = await cubit.save(_label.text);
          if (context.mounted && result != null) {
            Navigator.pop(context, (result.payload as ExpenseRevision).pocket);
          }
        },
      );
    },
  );
}
