part of '../group_screen.dart';

KitCategoryKind _kitCategory(ExpenseCategory category) =>
    KitCategoryKind.values.byName(category.name);

class _ExpenseFeedPreparation {
  _ExpenseFeedPreparation(this.data, this.locale, this.provisional);

  final _GroupData data;
  final String locale;
  final Set<OpId> provisional;
  final rows = <Pocket, List<ProjectedExpense>>{};
  final titles = <OpId, ({String display, String search})>{};
  final payers = <MemberId, String>{};
}

extension _ExpensesView on _GroupScreenState {
  _ExpenseFeedPreparation _prepareExpenseFeed(_GroupData data, String locale) {
    final cached = _expenseFeedPreparation;
    if (cached != null && cached.data == data && cached.locale == locale) {
      return cached;
    }
    final preparation = _ExpenseFeedPreparation(
      data,
      locale,
      _awaitingRate(data),
    );
    for (final item in workspace.expenses(data.projection)) {
      (preparation.rows[item.expense.pocket] ??= []).add(item);
      final title = _expenseLabel(data, item.effectiveOpId);
      preparation.titles[item.effectiveOpId] = (
        display: title,
        search: title.toLowerCase(),
      );
      preparation.payers.putIfAbsent(
        item.expense.payerId,
        () => _name(item.expense.payerId).toLowerCase(),
      );
    }
    return _expenseFeedPreparation = preparation;
  }

  Widget _expenses(
    BuildContext context,
    _GroupData data, {
    required bool hero,
    required String query,
  }) {
    final fiat = Pocket.fiat(data.created.defaultFiatCurrency);
    final selected = _expensesPocket ?? fiat;
    final satsStandard =
        data.created.accountingPolicy == AccountingPolicy.satsStandardAtT0;
    final fiatBlocked = satsStandard && selected != Pocket.sats;
    final posted = data.projection.netBalancesByPocket;
    final balance = posted[selected]?[data.me] ?? BigInt.zero;
    final other = selected == Pocket.sats ? fiat : Pocket.sats;
    final otherBalance = posted[other]?[data.me];
    final t = _l10n(context);
    final feed = _prepareExpenseFeed(data, t.localeName);
    final provisional = feed.provisional;
    final hasUnposted =
        satsStandard && data.projection.provisionalExpenses.isNotEmpty;
    final waiting = hasUnposted && (fiatBlocked || balance == BigInt.zero);
    final requests = workspace
        .offeredRequests(
          data.projection,
          workspace.repaymentPreview(data.local.groupId, data.projection),
        )
        .values
        .where((item) => item.request.debtorId == data.me)
        .toList();
    final requestPockets = requests.map((item) => item.request.pocket).toSet();
    final type = KitTheme.typeOf(context);
    final filtered =
        query.isNotEmpty || _filterMember != null || _filterCategory != null;
    bool notVoided(ProjectedExpense item) =>
        !_pendingVoidedExpenses.contains(item.rootOpId);
    final expenses = (feed.rows[selected] ?? const []).where(notVoided);
    final hasExpenses = _pendingVoidedExpenses.isEmpty
        ? feed.rows.isNotEmpty
        : feed.rows.values.any((items) => items.any(notVoided));
    final visible = expenses.where((item) {
      final expense = item.expense;
      final member = _filterMember;
      return (_filterCategory == null ||
              _filterCategory == _kitCategory(item.category)) &&
          (member == null ||
              expense.payerId == member ||
              expense.participants.any((share) => share.memberId == member)) &&
          (query.isEmpty ||
              feed.titles[item.effectiveOpId]!.search.contains(query) ||
              feed.payers[expense.payerId]!.contains(query));
    }).toList();
    final recent = hero ? _recentExpense : null;
    if (_revealExpense && recent != null) {
      final target = visible.indexWhere((item) => item.rootOpId == recent);
      if (target >= 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_revealExpense || recent != _recentExpense) return;
          final controller = _expensesMobileScroll;
          if (!controller.hasClients) return;
          _revealExpense = false;
          _revealNewExpense(controller, recent, target);
        });
      }
    }
    final waitingLabel = provisional.isNotEmpty
        ? t.balanceWaitingForRate
        : KitTheme.stringsOf(context).provisionalBalances;
    final markProvisional = expenses.any(
      (item) => !provisional.contains(item.effectiveOpId),
    );
    final shares = workspace.stayShares(data.projection, selected);
    final large = MediaQuery.textScalerOf(context).scale(15) > 19.5;
    final deferredSummary = hero && waiting && large && visible.isNotEmpty;
    final summary = KitStaySummaryStrip(
      share: kitAmount(shares[data.me] ?? BigInt.zero, selected),
      groupTotal: kitAmount(
        shares.values.fold(BigInt.zero, (a, b) => a + b),
        selected,
      ),
      onOpenBreakdown: () => unawaited(_staySheet(context, data, selected)),
      compactLabels: (t.shortGroup, t.shortShare),
      // The menu retains the same time-travel entry point without crowding the feed.
    );
    final otherDirection = switch (otherBalance) {
      null || BigInt()
          when (otherBalance == null || otherBalance == BigInt.zero) &&
              other == Pocket.sats &&
              hasUnposted =>
        waitingLabel,
      null => t.expenseCount(
        (feed.rows[other] ?? const []).where(notVoided).length,
      ),
      final value when value == BigInt.zero => t.atBalance,
      final value when value.isNegative => t.youOwe,
      _ => t.owedToYou,
    };
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _pocketSelector(context, fiat, selected, KitTab.expenses),
        const SizedBox(height: 8),
        ValueListenableBuilder(
          valueListenable: _shareStatus,
          builder: (context, state, _) {
            if (state !=
                (data.local.groupId, GroupShareState.unsharedLocalWrites)) {
              return const SizedBox.shrink();
            }
            final type = KitTheme.typeOf(context);
            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Semantics(
                liveRegion: true,
                child: Row(
                  children: [
                    const KitClockIcon(),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(t.groupShareUnshared, style: type.caption),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        if (provisional.isNotEmpty) ...[
          KitStatusLine(t.rateUnavailable, detail: t.pendingRateExplanation),
          const SizedBox(height: 4),
        ],
        if (selected == Pocket.sats) _satsHint(context),
        if (!widget.readOnly && data.me == null && !data.lostClaim)
          KitTextControl(
            t.whoAreYou,
            onTap: () => unawaited(_claimSheet(context, data)),
          ),
        if (hero)
          KitPersonalBalance(
            status: waiting
                ? waitingLabel
                : fiatBlocked || (satsStandard && !hasExpenses)
                ? t.bitcoinRepayments
                : null,
            eyebrow: waiting || fiatBlocked || (satsStandard && !hasExpenses)
                ? null
                : balance > BigInt.zero
                ? t.owedToYou
                : balance < BigInt.zero
                ? t.youOwe
                : t.yourBalance,
            balance:
                waiting ||
                    fiatBlocked ||
                    (satsStandard && !hasExpenses) ||
                    data.me == null
                ? null
                : kitAmount(balance.abs(), selected),
            onTapBalance: selected == Pocket.sats
                ? _settings.toggleBitcoinUnit
                : null,
            pendingLabel: requests.isEmpty
                ? null
                : t.pendingSettlementRequests(requests.length),
            onReview: requests.isEmpty
                ? null
                : () {
                    _selectPocket(
                      requestPockets.contains(selected)
                          ? selected
                          : requestPockets.first,
                    );
                    _change(() => _tab = KitTab.balances);
                  },
          ),
        if (!deferredSummary) summary,
        if (hero && waiting) const SizedBox(height: 6),
        if (hero)
          KitOtherPocketRow(
            summary: '${_pocketTitle(other, t)} · $otherDirection',
            amount: otherBalance == null || otherBalance == BigInt.zero
                ? null
                : kitAmount(otherBalance.abs(), other),
            onTap: () => _selectPocket(other),
          ),
        if (_filtersOpen)
          KitExpenseFilterBar(
            searchController: _search,
            participants: [
              for (final id in data.projection.members.keys)
                (id: id, name: _memberLabel(data, id)),
            ],
            selectedParticipant: _filterMember,
            onParticipantSelected: (value) =>
                _change(() => _filterMember = value),
            selectedCategory: _filterCategory,
            onCategorySelected: (value) =>
                _change(() => _filterCategory = value),
            onClearCategory: () => _change(() => _filterCategory = null),
          ),
        if (filtered && !_filtersOpen)
          KitTextControl(
            t.searchAndFilter,
            onTap: () => _change(() => _filtersOpen = true),
            size: 12,
            alignment: Alignment.centerLeft,
            padding: EdgeInsets.zero,
          ),
        ColoredBox(
          color: type.colors.hairline,
          child: const SizedBox(height: 1),
        ),
        if (visible.isEmpty) ...[
          const SizedBox(height: 12),
          Text(
            filtered ? t.noResults : t.noExpenses,
            style: type.style(18, weight: 800),
          ),
          if (_canWrite && data.projection.expenses.isEmpty)
            KitTextControl(
              t.firstExpenseButton,
              primary: true,
              onTap: () => unawaited(_expenseSheet(context, data)),
            ),
          KitTextControl(
            t.inviteFriends,
            onTap: () => unawaited(_inviteSheet(context, data, selected)),
          ),
        ],
      ],
    );
    return KitEdgeFade(
      child: ListView.builder(
        key: PageStorageKey(hero ? 'expenses-mobile' : 'expenses-desktop'),
        controller: hero ? _expensesMobileScroll : _expensesDesktopScroll,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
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
                  padding: const EdgeInsets.only(top: 6, bottom: 2),
                  child: Text(
                    date,
                    style: type.style(
                      12,
                      weight: 700,
                      color: type.colors.secondary,
                    ),
                  ),
                ),
              _ExpenseHighlight(
                highlighted: recent == item.rootOpId,
                anchor: recent == item.rootOpId ? _recentExpenseAnchor : null,
                expense: item.rootOpId,
                child: KitExpenseListTile(
                  title: feed.titles[item.effectiveOpId]!.display,
                  payer: _name(expense.payerId),
                  payerLabel: expense.payerId == data.me
                      ? expense.kind == ExpenseKind.refund
                            ? t.receivedByYou
                            : t.paidByYou
                      : null,
                  payerMark: _memberMark(data, expense.payerId),
                  statusLabel:
                      markProvisional &&
                          provisional.contains(item.effectiveOpId)
                      ? t.provisionalRate
                      : null,
                  amount: kitAmount(expense.amount, expense.pocket),
                  kind: expense.kind,
                  categoryKind: _kitCategory(expense.category),
                  redacted:
                      (data.ops[item.effectiveOpId]?.redactedMask ?? 0) & 1 !=
                      0,
                  verification:
                      expense.evidence?.verificationStatus ??
                      VerificationStatus.none,
                  onTap: () => unawaited(_expenseDetail(context, data, item)),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _revealNewExpense(ScrollController controller, OpId id, int index) {
    if (!controller.hasClients) return;
    if (index == 0) controller.jumpTo(0);
    if (_recentExpenseAnchor.currentContext == null) {
      controller.jumpTo(
        (index * 64.0).clamp(0, controller.position.maxScrollExtent),
      );
    }
    // A backdated row can be outside the lazy layout, and rows can wrap to
    // different heights. Search using indices actually laid out by the list.
    var lower = 0.0;
    double? upper;
    void refine(int remaining) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || id != _recentExpense || !controller.hasClients) return;
        final target = _recentExpenseAnchor.currentContext;
        if (target != null) {
          unawaited(Scrollable.ensureVisible(target));
          return;
        }
        if (remaining == 0) return;
        final position = controller.position;
        RenderSliverList? list;
        void findList(RenderObject node) {
          if (list != null) return;
          if (node is RenderSliverList) {
            list = node;
          } else {
            node.visitChildren(findList);
          }
        }

        final scrollable = position.context.storageContext.findRenderObject();
        if (scrollable != null) findList(scrollable);
        if (list case final sliver?) {
          final first = sliver.firstChild;
          final last = sliver.lastChild;
          if (first == null || last == null) return;
          if (index + 1 > sliver.indexOf(last)) {
            lower = position.pixels;
          } else if (index + 1 < sliver.indexOf(first)) {
            upper = position.pixels;
          } else {
            return;
          }
          final top = upper ?? position.maxScrollExtent;
          final middle = (lower + top) / 2;
          final next = (top - lower < 2 ? top : middle).clamp(
            0.0,
            position.maxScrollExtent,
          );
          if ((position.pixels - next).abs() < .5) return;
          controller.jumpTo(next);
          refine(remaining - 1);
        }
      });
    }

    refine(16);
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
    if (date == today) return _t.today;
    if (date == yesterday) return _t.yesterday;
    return '${day.day.toString().padLeft(2, '0')}/${day.month.toString().padLeft(2, '0')}/${day.year}';
  }

  String _expenseLabel(_GroupData data, OpId id) {
    final row = data.ops[id];
    final t = _t;
    if ((row?.redactedMask ?? 0) & 1 != 0) return t.redactedLabel;
    return row?.openings[CommitmentFieldId.label]?.value ??
        switch (row?.op.payload) {
          SettlementRecorded() => t.settlement,
          ExpenseRevision(kind: ExpenseKind.advance) => t.advance,
          ExpenseRevision(kind: ExpenseKind.refund) => t.refund,
          _ => t.expense,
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
      delta: kitAmount(t0 - current, Pocket.sats, signed: true),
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
    final t = _l10n(context);
    await _listSheet<void>(
      context,
      t.yourTripShare,
      (_) => [
        KitFormattedAmount(
          prefix: '${t.myShare} · ',
          amount: kitAmount(shares[data.me] ?? BigInt.zero, pocket),
        ),
        KitFormattedAmount(
          prefix: '${t.youAdvanced} · ',
          amount: kitAmount(advanced, pocket),
        ),
        KitFormattedAmount(
          prefix: '${t.groupTotal} · ',
          amount: kitAmount(total, pocket),
        ),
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
    final t = _l10n(context);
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
      bitcoinUnit: _settings.state.bitcoinUnit,
      l10n: t,
    );
    final sourceRow = data.ops[(editing ?? duplicate)?.effectiveOpId];
    final mobile = MediaQuery.sizeOf(context).width < 600;
    final form = GlobalKey<_ExpenseFormState>();
    _expenseForms.add(form);
    try {
      final result = await _sheet<SignedLedgerOp>(
        context,
        (sheet) => _ExpenseForm(
          key: form,
          cubit: cubit,
          viewer: member,
          names: Map.of(data.names),
          onToggleBitcoinUnit: () {
            _settings.toggleBitcoinUnit();
            cubit.setBitcoinUnit(_settings.state.bitcoinUnit);
          },
          initialLabel:
              sourceRow?.openings[CommitmentFieldId.label]?.value ?? '',
          dateLabel: mobile
              ? (minute) => _entryDayLabel(context, minute)
              : _dayLabel,
          pickDate: _pickExpenseDate,
          mobileFiat: mobile
              ? Pocket.fiat(data.created.defaultFiatCurrency)
              : null,
          startWithKeypad: editing == null && duplicate == null,
          today: () => workspace.clock().toLocal(),
          onDateSelected: _expenseMinute,
          addParticipant: (context) => _textSheet(
            context,
            _l10n(context).addParticipantLabel,
            _l10n(context).firstNameLabel,
            _l10n(context).addAction,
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
          paste: () => _pasteOrPrompt(sheet, _l10n(sheet).bolt11InvoiceLabel),
          satsHint: _satsHint,
        ),
      );
      if (result != null && mounted && _group == data.local.groupId) {
        _selectPocket((result.payload as ExpenseRevision).pocket);
        if (mobile && editing == null && duplicate == null) {
          _expenseHighlightTimer?.cancel();
          _change(() {
            _tab = KitTab.expenses;
            _search.clear();
            _filterMember = null;
            _filterCategory = null;
            _recentExpense = result.opId;
            _revealExpense = true;
          });
          await _refresh();
          if (!mounted ||
              _group != data.local.groupId ||
              _recentExpense != result.opId) {
            return;
          }
          _expenseHighlightTimer = Timer(
            const Duration(milliseconds: 2100),
            _dismissExpenseNotice,
          );
        }
        unawaited(_backfill());
      }
    } finally {
      _expenseForms.remove(form);
      await cubit.close();
      _openWaitingInvite();
    }
  }

  void _dismissExpenseNotice() {
    _expenseHighlightTimer?.cancel();
    _change(() {
      _recentExpense = null;
      _revealExpense = false;
    });
  }

  String _entryDayLabel(BuildContext context, int minute) {
    final relative = _dayLabel(minute);
    if (relative == _t.today || relative == _t.yesterday) return relative;
    final date = _localExpenseDate(minute);
    return KitTheme.stringsOf(context)
        .formatCalendarDayLabel(date.day, date.month, date.year);
  }

  DateTime _localExpenseDate(int minute) => DateTime.fromMillisecondsSinceEpoch(
    minute * 60000,
    isUtc: true,
  ).toLocal();

  Future<int?> _pickExpenseDate(BuildContext context, int current) async {
    final now = workspace.clock().toLocal();
    final existingLocal = DateTime.fromMillisecondsSinceEpoch(
      current * 60000,
      isUtc: true,
    ).toLocal();
    final picked = await _sheet<DateTime>(
      context,
      (sheet) => KitCalendarPickerSheet(
        initialDate: existingLocal,
        today: now,
        onSelect: (day) => Navigator.pop(sheet, day),
        onDismiss: () => Navigator.pop(sheet),
      ),
    );
    return picked == null ? null : _expenseMinute(picked, current);
  }

  int _expenseMinute(DateTime picked, int current) {
    final now = workspace.clock().toLocal();
    final existingLocal = _localExpenseDate(current);
    if (picked.year == existingLocal.year &&
        picked.month == existingLocal.month &&
        picked.day == existingLocal.day) {
      return current;
    }
    if (picked.year == now.year &&
        picked.month == now.month &&
        picked.day == now.day) {
      return workspace.nowMinute;
    }
    return CoarseHlc.utcMinute(
      DateTime(picked.year, picked.month, picked.day, 12).toUtc(),
    );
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
    final provisional =
        data.created.accountingPolicy == AccountingPolicy.satsStandardAtT0 &&
        data.projection.provisionalExpenses.any(
          (op) => op.opId == item.effectiveOpId,
        );
    final converted =
        data.created.accountingPolicy == AccountingPolicy.satsStandardAtT0 &&
        expense.pocket != Pocket.sats &&
        item.t0Rate?.finality == RateFinality.finalized &&
        !provisional;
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
    final t = _l10n(context);
    final title = _expenseLabel(data, op.opId);
    final type = KitTheme.typeOf(context);
    final strings = KitTheme.stringsOf(context);
    final categoryLabel = strings.categoryLabel(_kitCategory(expense.category));
    final advance = expense.kind == ExpenseKind.advance;
    final refund = expense.kind == ExpenseKind.refund;
    final movements = advance
        ? <MemberId, BigInt>{
            expense.payerId: shares.entries
                .where((entry) => entry.key != expense.payerId)
                .fold(BigInt.zero, (sum, entry) => sum + entry.value),
            for (final entry in shares.entries)
              if (entry.key != expense.payerId) entry.key: -entry.value,
          }
        : {
            for (final entry in shares.entries)
              entry.key: refund ? -entry.value : entry.value,
          };
    final personalLabel = advance
        ? strings.expenseKindAdvance
        : refund
        ? t.refundedShare
        : t.shortShare;
    final personalAmount = movements[data.me];
    final payer = _name(expense.payerId);
    final payerLabel = switch ((expense.payerId == data.me, expense.kind)) {
      (true, ExpenseKind.refund) => t.receivedByYou,
      (true, _) => t.paidByYou,
      (false, ExpenseKind.refund) => strings.receivedBy(payer),
      (_, ExpenseKind.advance) => strings.fromPayer(
        _memberLabel(data, expense.payerId),
      ),
      _ => strings.paidBy(payer),
    };
    const gutter = EdgeInsets.symmetric(horizontal: 16);
    Widget rule() =>
        SizedBox(height: 1, child: ColoredBox(color: type.colors.hairline));
    var showOptions = false;
    final action = await _sheet<Object>(context, (sheet) {
      final date = DateTime.fromMillisecondsSinceEpoch(
        expense.occurredAtUtcMinute * 60000,
        isUtc: true,
      ).toLocal();
      final categoryAndDate =
          '${strings.formatCalendarDayLabel(date.day, date.month, date.year)} · $categoryLabel';
      final options = [
        if (chainUrl != null)
          KitTextControl(
            t.copyMempoolLink,
            onTap: () => Navigator.pop(sheet, chainUrl),
          ),
        if (mayRedact)
          for (final field in op.commitments.keys)
            if (row.openings.containsKey(field))
              KitTextControl(
                field == CommitmentFieldId.label
                    ? t.redactLabelAction
                    : t.redactReferenceAction,
                onTap: () => Navigator.pop(sheet, field),
              ),
        if (mayDelete)
          KitTextControl(
            t.deleteAction,
            onTap: () => Navigator.pop(sheet, const OpVoidedIntent()),
          ),
      ];
      return SizedBox(
        height:
            MediaQuery.sizeOf(sheet).height *
            (MediaQuery.sizeOf(sheet).width < 600 ? .94 : .72),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            KitSheetHeader(
              title: t.expenseDetail,
              onDismiss: () => Navigator.pop(sheet),
            ),
            rule(),
            Expanded(
              child: KitEdgeFade(
                child: StatefulBuilder(
                  builder: (context, setState) => ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                    children: [
                      Text(title, style: type.style(23, weight: 800)),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: KitFormattedAmount(
                          amount: kitAmount(expense.amount, expense.pocket),
                          keepWhole: true,
                          style: type.amountBalanceHero,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            _memberMark(data, expense.payerId),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    payerLabel,
                                    style: type.style(16, weight: 700),
                                  ),
                                  Text(categoryAndDate, style: type.caption),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (provisional &&
                          item.t0Rate?.finality != RateFinality.finalized)
                        KitStatusLine(
                          t.rateUnavailable,
                          detail: t.pendingRateExplanation,
                        )
                      else if (provisional)
                        Text(strings.provisionalBalances, style: type.caption)
                      else if (item.t0Rate?.finality == RateFinality.finalized)
                        Text(t.rateFrozen, style: type.caption),
                      if (data.me != null &&
                          (!advance || personalAmount != null)) ...[
                        rule(),
                        KitAmountRow(
                          title: personalLabel,
                          amount: kitAmount(
                            personalAmount ?? BigInt.zero,
                            sharePocket,
                            signed: advance || refund,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Text(
                        advance ? strings.expenseKindAdvance : t.splitLabel,
                        style: type.caption,
                      ),
                      const SizedBox(height: 8),
                      for (final entry in movements.entries) ...[
                        rule(),
                        KitAmountRow(
                          title: _memberLabel(data, entry.key),
                          leading: _memberMark(data, entry.key),
                          amount: kitAmount(
                            entry.value,
                            sharePocket,
                            signed: advance || refund,
                          ),
                        ),
                      ],
                      if (item.lastEditedByMemberId case final editor?)
                        Text(
                          editor == data.me
                              ? t.editedByYou
                              : t.expenseEditedBy(_name(editor)),
                        ),
                      if (expense.evidence case final evidence?)
                        Text(verificationLabel(evidence.verificationStatus, t)),
                      if (_canWrite) ...[
                        const SizedBox(height: 16),
                        KitTextControl(
                          t.duplicateAction,
                          secondary: true,
                          onTap: () => Navigator.pop(sheet, 'duplicate'),
                        ),
                      ],
                      if (options.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        KitDisclosureControl(
                          t.moreOptions,
                          expanded: showOptions,
                          onTap: () =>
                              setState(() => showOptions = !showOptions),
                        ),
                        if (showOptions) ...options,
                      ],
                    ],
                  ),
                ),
              ),
            ),
            if (_canWrite) ...[
              rule(),
              Padding(
                padding: gutter.add(const EdgeInsets.symmetric(vertical: 8)),
                child: KitTextControl(
                  t.editAction,
                  primary: true,
                  onTap: () => Navigator.pop(sheet, 'edit'),
                ),
              ),
            ],
          ],
        ),
      );
    });
    if (!context.mounted) return;
    switch (action) {
      case 'edit':
        await _expenseSheet(context, _data ?? data, editing: item);
      case 'duplicate':
        await _expenseSheet(context, _data ?? data, duplicate: item);
      case OpVoidedIntent():
        final confirmed = await _listSheet<bool>(
          context,
          t.deleteExpenseTitle,
          (sheet) => [
            Text(t.deleteExpenseConsequence),
            KitTextControl(
              t.deleteExpenseAction,
              primary: true,
              onTap: () => Navigator.pop(sheet, true),
            ),
          ],
        );
        if (confirmed != true) return;
        _scheduleVoidExpense(data.local.groupId, item.rootOpId);
      case final CommitmentFieldId field:
        await _act(() async {
          await workspace.append(
            data.local.groupId,
            EvidenceRedacted(targetOpId: op.opId, fieldId: field),
          );
        }, done: t.detailsRedacted);
      case final String url:
        await _act(() => io.copy(url), done: t.linkCopied);
    }
  }
}

class _ExpenseHighlight extends StatelessWidget {
  const _ExpenseHighlight({
    required this.highlighted,
    required this.anchor,
    required this.expense,
    required this.child,
  });

  final bool highlighted;
  final GlobalKey? anchor;
  final OpId expense;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    key: anchor,
    clipBehavior: Clip.none,
    children: [
      if (highlighted)
        Positioned.fill(
          left: -8,
          right: -8,
          child: IgnorePointer(
            child: ColoredBox(
              key: ValueKey('recent-expense-$expense'),
              color: KitTheme.colorsOf(context).ink.withValues(alpha: .10),
            ),
          ),
        ),
      Padding(
        padding: EdgeInsets.symmetric(vertical: highlighted ? 8 : 0),
        child: child,
      ),
    ],
  );
}

class OpVoidedIntent {
  const OpVoidedIntent();
}

class _ExpenseForm extends StatefulWidget {
  const _ExpenseForm({
    super.key,
    required this.cubit,
    required this.viewer,
    required this.names,
    required this.onToggleBitcoinUnit,
    required this.pick,
    required this.paste,
    required this.initialLabel,
    required this.dateLabel,
    required this.pickDate,
    required this.addParticipant,
    required this.mobileFiat,
    required this.startWithKeypad,
    required this.today,
    required this.onDateSelected,
    required this.satsHint,
  });
  final ExpensesCubit cubit;
  final MemberId viewer;
  final Map<MemberId, String> names;
  final VoidCallback onToggleBitcoinUnit;
  final Future<MemberId?> Function(BuildContext, String, Iterable<MemberId>)
  pick;
  final Future<String?> Function() paste;
  final String initialLabel;
  final String Function(int) dateLabel;
  final Future<int?> Function(BuildContext, int) pickDate;
  final Future<String?> Function(BuildContext) addParticipant;
  final Pocket? mobileFiat;
  final bool startWithKeypad;
  final DateTime Function() today;
  final int Function(DateTime, int) onDateSelected;
  final WidgetBuilder satsHint;

  @override
  State<_ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends State<_ExpenseForm> {
  late final _label = TextEditingController(text: widget.initialLabel);
  late final ExpenseDraft _initial;
  String? _labelBeforeSplit;
  int _splitRevision = 0;
  final _exact = <MemberId, TextEditingController>{};
  final _percentages = <MemberId, TextEditingController>{};
  bool _adding = false;
  bool _submitting = false;

  bool get hasUnsavedInput {
    final draft = widget.cubit.state;
    bool sameMap<K, V>(Map<K, V> a, Map<K, V> b) =>
        a.length == b.length &&
        a.entries.every((entry) => b[entry.key] == entry.value);
    return _submitting ||
        _adding ||
        _label.text != widget.initialLabel ||
        draft.pocket != _initial.pocket ||
        draft.kind != _initial.kind ||
        draft.digits != _initial.digits ||
        draft.payer != _initial.payer ||
        draft.beneficiary != _initial.beneficiary ||
        draft.category != _initial.category ||
        draft.mode != _initial.mode ||
        draft.time != _initial.time ||
        draft.evidence != _initial.evidence ||
        !sameMap(draft.weights, _initial.weights) ||
        !sameMap(draft.exact, _initial.exact) ||
        !sameMap(draft.percentages, _initial.percentages) ||
        draft.excludedFromPercentage.length !=
            _initial.excludedFromPercentage.length ||
        !draft.excludedFromPercentage.containsAll(
          _initial.excludedFromPercentage,
        );
  }

  @override
  void initState() {
    super.initState();
    _initial = widget.cubit.state;
    _label.addListener(_updateLabel);
    _updateLabel();
    unawaited(widget.cubit.refreshQuote());
  }

  void _updateLabel() => unawaited(widget.cubit.updateLabel(_label.text));

  void _syncControllers(
    Map<MemberId, TextEditingController> fields,
    Map<MemberId, String> values,
  ) {
    for (final MapEntry(key: id, value: controller) in fields.entries) {
      final text = values[id] ?? '';
      if (controller.text == text) continue;
      final selection = controller.selection;
      controller.value = TextEditingValue(
        text: text,
        selection: selection.isValid
            ? selection.copyWith(
                baseOffset: selection.baseOffset.clamp(0, text.length),
                extentOffset: selection.extentOffset.clamp(0, text.length),
              )
            : TextSelection.collapsed(offset: text.length),
      );
    }
  }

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
  ) => BlocConsumer<ExpensesCubit, ExpenseDraft>(
    bloc: widget.cubit,
    listenWhen: (before, after) =>
        !identical(before.exact, after.exact) ||
        !identical(before.percentages, after.percentages),
    listener: (_, draft) {
      _syncControllers(_exact, draft.exact);
      _syncControllers(_percentages, draft.percentages);
    },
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
      final t = _l10n(context);
      final separator = numberSeparatorsForLocale(t.localeName)
          .decimalSeparator;
      final self = draft.payer == widget.viewer;
      final strings = KitTheme.stringsOf(context);
      final showAccountingRate =
          widget.mobileFiat == null ||
          cubit.editing?.t0Rate?.finality == RateFinality.finalized ||
          cubit.policy == AccountingPolicy.satsStandardAtT0;
      String? perPerson() {
        if (draft.kind != ExpenseKind.expense ||
            draft.mode != SplitMode.equal ||
            preview == null) {
          return null;
        }
        final shares = preview.amounts.values.toList()..sort();
        if (shares.isEmpty) return null;
        final low = kitAmount(shares.first, preview.pocket);
        final high = kitAmount(shares.last, preview.pocket);
        final shown = localizedAmountText(high, cubit.bitcoinUnit, t);
        return t.entryPerPerson(
          shares.first == shares.last
              ? shown
              : '${low.digitsFor(cubit.bitcoinUnit, strings.groupSeparator, strings.decimalSeparator)}–$shown',
        );
      }

      final payerName = name(draft.payer).trim();
      String initials(MemberId id) {
        final raw = name(id).trim();
        return raw.isEmpty
            ? '?'
            : String.fromCharCode(raw.runes.first).toUpperCase();
      }

      final selected = cubit.splitParticipants;
      final exactMode = draft.mode == SplitMode.exactAmounts;
      final percentageLeft = cubit.percentageRemainder;
      final splitCanDistribute =
          selected.isNotEmpty &&
          (exactMode
              ? remaining != null &&
                    remaining > BigInt.zero &&
                    cubit.exactInputsValid
              : percentageMode && percentageLeft != null && percentageLeft > 0);
      final amount = parseAmount(
        draft.digits,
        draft.pocket,
        allowZero: true,
        bitcoinUnit: cubit.bitcoinUnit,
      );
      final included = switch (draft.mode) {
        SplitMode.exactAmounts =>
          cubit.exactAmounts.values
              .where((share) => share > BigInt.zero)
              .length,
        SplitMode.percentages =>
          percentages.values
              .where((value) => value != null && value > 0)
              .length,
        _ => draft.weights.values.where((weight) => weight > 0).length,
      };
      final hasZeroSelectedPercentage =
          percentageMode && selected.any((id) => percentages[id] == 0);
      final splitError = amount == null || amount == BigInt.zero
          ? strings.enterPositiveAmount
          : cubit.fixedSharesExceedTotal
          ? t.splitFixedExceedsTotal
          : selected.isEmpty
          ? strings.nobodyShares
          : switch (draft.mode) {
              SplitMode.exactAmounts when cubit.shares == null =>
                t.splitExactRequired,
              SplitMode.percentages
                  when cubit.shares == null || hasZeroSelectedPercentage =>
                t.splitPercentRequired,
              _ when cubit.shares == null => t.validateAmountSplit,
              _ => null,
            };
      final hasRemainder =
          exactMode && remaining != null && remaining != BigInt.zero;
      final hasPercentRemainder =
          percentageMode && percentageLeft != null && percentageLeft != 0;
      final splitStatus = switch ((exactMode, percentageMode)) {
        (true, _) when !cubit.exactInputsValid => t.splitExactRequired,
        (_, true) when percentageLeft == null => t.splitPercentRequired,
        (true, _) when remaining == null => strings.enterPositiveAmount,
        (true, _) when hasRemainder =>
          remaining.isNegative ? t.splitExcess : t.splitRemainder,
        (_, true) when hasPercentRemainder =>
          percentageLeft < 0 ? t.splitExcess : t.splitRemainder,
        (_, true) when hasZeroSelectedPercentage => t.splitPercentRequired,
        (true, _) || (_, true) => t.splitComplete,
        _ => t.splitSelectionCount(selected.length, keys.length),
      };
      final sheet = KitKineticKeypadSheet(
        mobile: switch (widget.mobileFiat) {
          final fiat? => KitMobileEntry(
            fiat: kitPocket(fiat),
            amount: amount == null ? null : kitAmount(amount, draft.pocket),
            enterAmount: t.entryAmount,
            finish: t.entryFinish,
            finishLong: t.entryFinishLong,
            provisionalRate: t.provisionalRate,
            title: t.entryTitle,
            startWithKeypad: widget.startWithKeypad,
            payer: self ? t.youMember : name(draft.payer),
            payerMark: KitParticipantMark(
              id: draft.payer,
              initials: payerName.isEmpty
                  ? '?'
                  : String.fromCharCode(payerName.runes.first).toUpperCase(),
            ),
            splitEditor: KitMobileSplit(
              title: t.splitLabel,
              modeTitles: [
                t.splitEqualShort,
                t.splitPartsShort,
                strings.splitModeLabel(KitSplitMode.exactAmounts),
                '%',
              ],
              included: selected,
              participants: t.splitParticipants,
              share: t.splitQuote,
              inputColumn: switch (draft.mode) {
                SplitMode.exactAmounts => t.splitAmountEntered,
                SplitMode.percentages => t.splitPercentColumn,
                _ => t.splitPartsShort,
              },
              inputLabel: (name) => percentageMode
                  ? strings.percentageOf(name)
                  : t.splitAmountFor(name),
              reason: splitError,
              status: splitStatus,
              remainder: hasRemainder && cubit.exactInputsValid
                  ? kitAmount(remaining.abs(), draft.pocket)
                  : null,
              percentageRemainder: hasPercentRemainder
                  ? '${formatPercentageDigits(percentageLeft.abs(), decimalSeparator: separator, trimZeros: true)}\u00a0%'
                  : null,
              remainderLabel: t.splitDistributeRemainder,
              onDistributeRemainder: splitCanDistribute
                  ? cubit.distributeRemaining
                  : null,
              onOpen: () {
                _splitRevision++;
                _labelBeforeSplit = _label.text;
                cubit.openSplit();
              },
              onClose: (applied) {
                _splitRevision++;
                cubit.closeSplit(applied);
                if (_labelBeforeSplit case final before? when !applied) {
                  _label.text = before;
                }
                _labelBeforeSplit = null;
              },
              onToggleParticipant: cubit.toggleSplitParticipant,
            ),
            payerCaption: switch ((draft.kind, self)) {
              (ExpenseKind.expense, true) => t.paidByYou,
              (ExpenseKind.refund, true) => t.receivedByYou,
              (ExpenseKind.refund, _) => strings.receivedBy(name(draft.payer)),
              (ExpenseKind.advance, _) => strings.fromPayer(
                self ? t.youMember : name(draft.payer),
              ),
              _ => strings.paidBy(name(draft.payer)),
            },
            split: t.entryForCount(included),
            perPerson: perPerson(),
            categoryLabel: t.entryCategory,
            segmentLabels: (pocket) {
              final title = pocket.isSats
                  ? t.bitcoin
                  : fiat.currency == Currency.eur
                  ? t.euros
                  : pocket.code;
              return (title: title, destination: title);
            },
            calendar: (back) => KitCalendarPickerSheet(
              initialDate: DateTime.fromMillisecondsSinceEpoch(
                draft.time * 60000,
                isUtc: true,
              ).toLocal(),
              today: widget.today(),
              onSelect: (date) {
                cubit.setTime(widget.onDateSelected(date, draft.time));
                unawaited(cubit.refreshQuote());
                back();
              },
              onBack: back,
              onDismiss: () => Navigator.pop(context),
            ),
          ),
          null => null,
        },
        amount: KitAmount.draft(draft.digits, kitPocket(draft.pocket)),
        titleController: _label,
        kind: draft.kind,
        isEditing: cubit.editing != null,
        submitLabel: cubit.editing == null ? t.addAction : t.saveAction,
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
        onToggleBitcoinUnit: widget.onToggleBitcoinUnit,
        onPasteBolt11: () async {
          final revision = _splitRevision;
          final text = await widget.paste();
          if (!mounted || text == null || revision != _splitRevision) return;
          final memo = await cubit.pasteInvoice(text);
          if (mounted &&
              memo != null &&
              revision == _splitRevision &&
              _label.text.isEmpty) {
            _label.text = memo;
          }
        },
        payer: name(draft.payer),
        beneficiary: beneficiary == null ? null : name(beneficiary),
        onPayer: () async {
          final payer = await widget.pick(context, t.whoPaid, keys);
          if (mounted && payer != null) cubit.setPayer(payer);
        },
        onBeneficiary: () async {
          final member = await widget.pick(
            context,
            t.whoReceived,
            keys.where((id) => id != draft.payer),
          );
          if (mounted && member != null) cubit.setBeneficiary(member);
        },
        participants: [
          for (final id in keys)
            KitSplitParticipant(
              id: id,
              name: widget.mobileFiat != null && id == widget.viewer
                  ? t.youMember
                  : name(id),
              initials: initials(id),
              weight:
                  (percentageMode ? percentages[id] : draft.weights[id]) ?? 0,
              defaultWeight: cubit.defaults[id]!,
            ),
        ],
        onWeightChanged: cubit.setWeight,
        splitMode: KitSplitMode.values.byName(draft.mode.name),
        onSplitModeChanged: (value) => cubit.setMode(
          SplitMode.values.byName(value.name),
          seedPercentages: widget.mobileFiat != null,
        ),
        participantShares: {
          for (final id in keys)
            id: kitAmount(
              preview?.amounts[id] ??
                  (exactMode ? cubit.exactAmounts[id] : null) ??
                  BigInt.zero,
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
              entry.key: formatPercentageDigits(
                value,
                decimalSeparator: separator,
                trimZeros: true,
              ),
        },
        totalPercentageLabel: t.totalPercentage(
          formatPercentageDigits(points, decimalSeparator: separator),
        ),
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
          (sats: final BigInt sats, finalized: true) when showAccountingRate =>
            kitAmount(sats, Pocket.sats),
          _ => null,
        },
        provisionalOffline:
            showAccountingRate &&
            draft.pocket != Pocket.sats &&
            draft.checkedQuote &&
            draft.quote?.finality != RateFinality.finalized,
        rateLabel:
            draft.message ??
            (!showAccountingRate || draft.pocket == Pocket.sats
                ? null
                : draft.quote?.finality == RateFinality.finalized
                ? t.rateFrozen
                : draft.checkedQuote
                ? null
                : t.rateSearching),
        inlineHint: draft.pocket == Pocket.sats
            ? widget.satsHint(context)
            : null,
        busy: draft.saving,
        submitError: cubit.canSave
            ? null
            : cubit.fixedSharesExceedTotal
            ? t.splitFixedExceedsTotal
            : t.validateAmountSplit,
        onSubmit: () async {
          if (_submitting) return;
          _submitting = true;
          try {
            final result = await cubit.save(_label.text);
            if (context.mounted && result != null) {
              Navigator.pop(context, result);
              return;
            }
            _submitting = false;
          } on Object {
            _submitting = false;
            rethrow;
          }
        },
      );
      return IgnorePointer(
        ignoring: draft.saving,
        child: ExcludeFocus(excluding: draft.saving, child: sheet),
      );
    },
  );
}
