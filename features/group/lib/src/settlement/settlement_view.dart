part of '../group_screen.dart';

String _settlementAmountText(
  BigInt amount,
  Pocket pocket,
  BitcoinUnit unit,
  BagatelleLocalizations t,
) {
  final value = localizedAmountText(kitAmount(amount, pocket), unit, t);
  final suffix = value.lastIndexOf(' ');
  return suffix < 0 ? value : value.replaceRange(suffix, suffix + 1, '\u00a0');
}

extension _SettlementView on _GroupScreenState {
  Widget _repaymentChoiceRow(
    BuildContext context,
    _GroupData data,
    OpenSettlementRequest request,
    VoidCallback? open, {
    bool showDate = false,
  }) {
    final t = _l10n(context);
    final creditor = _memberLabel(data, request.request.creditorId);
    final amount = kitAmount(request.remainingAmount, request.request.pocket);
    final date = showDate ? _repaymentDate(context, request.op) : null;
    final label = data.me == request.request.creditorId
        ? t.repaymentRequestHeading(
            amount.spokenIn(context),
            _memberLabel(data, request.request.debtorId),
          )
        : t.settlementRequestFrom(
            creditor,
            localizedAmountText(amount, _settings.state.bitcoinUnit, t),
          );
    return KitAmountRow(
      title: data.me == request.request.creditorId
          ? t.requestChoiceFor(_memberLabel(data, request.request.debtorId))
          : t.requestChoiceFrom(creditor),
      label: date == null ? label : '$label · $date',
      subtitle: date,
      amount: amount,
      chevron: open != null,
      onTap: open,
    );
  }

  Future<SettlementExpectation?> _chooseRepaymentRequest(
    BuildContext context,
    _GroupData data,
    SettlementExpectation initial,
    List<OpenSettlementRequest> requests, {
    bool allowWithoutRequest = true,
  }) async {
    final t = _l10n(context);
    final selection = await _listSheet<({OpenSettlementRequest? request})>(
      context,
      t.chooseRepaymentRequest,
      (sheet) => [
        for (final choice in requests)
          _repaymentChoiceRow(
            sheet,
            data,
            choice,
            () => Navigator.pop(sheet, (request: choice)),
            showDate: requests.any(
              (other) =>
                  other != choice &&
                  other.remainingAmount == choice.remainingAmount,
            ),
          ),
        if (allowWithoutRequest)
          KitTextControl(
            t.repaymentWithoutRequest,
            onTap: () =>
                Navigator.pop(sheet, (request: null as OpenSettlementRequest?)),
          ),
      ],
    );
    if (selection == null || !context.mounted || _group != data.local.groupId) {
      return null;
    }
    final result = SettlementExpectation(
      transfer: initial.transfer,
      owed: initial.owed,
      request: selection.request,
      withoutRequest: selection.request == null,
      disputedSource: initial.disputedSource,
    );
    return await _reviewRequestChoice(context, data, result) ? result : null;
  }

  Future<bool> _reviewRequestChoice(
    BuildContext context,
    _GroupData data,
    SettlementExpectation choice,
  ) async {
    final group = data.local.groupId;
    try {
      final latest = await workspace.project(group);
      if (!context.mounted ||
          _group != group ||
          !_canWrite ||
          await workspace.boundMember(group, latest) != data.me) {
        return false;
      }
      if (!context.mounted || _group != group) return false;
      workspace.checkSettlement(
        latest,
        choice,
        preview: workspace.repaymentPreview(group, latest),
      );
      return true;
    } on Object {
      if (context.mounted && _group == group) {
        _feedback(_l10n(context).settlementChangedError);
      }
      return false;
    }
  }

  String _spokenTransfer(
    BuildContext context,
    _GroupData data,
    SuggestedTransfer transfer,
  ) {
    final t = _l10n(context);
    final amount = kitAmount(
      transfer.amount,
      transfer.pocket,
    ).spokenIn(context);
    if (data.me == transfer.debtorId) {
      return '${t.oweToMember(_name(transfer.creditorId))} · $amount';
    }
    if (data.me == transfer.creditorId) {
      return '${t.memberOwesYou(_name(transfer.debtorId))} · $amount';
    }
    return t.debtBetween(
      _name(transfer.debtorId),
      _name(transfer.creditorId),
      amount,
    );
  }

  Widget _transferCard(
    BuildContext context,
    _GroupData data,
    SuggestedTransfer transfer, {
    required VoidCallback dismiss,
    required bool Function() isOpen,
  }) {
    final t = _l10n(context);
    final group = data.local.groupId;
    final requests = workspace
        .settlementRequests(
          data.projection,
          transfer,
          preview: workspace.repaymentPreview(group, data.projection),
        )
        .toList();
    final request = requests.firstOrNull;
    final expectation = SettlementExpectation(
      transfer: transfer,
      owed: transfer.amount,
      request: request,
    );
    final party =
        data.me == transfer.creditorId || data.me == transfer.debtorId;
    final requestBlockStatus = workspace.pendingRepayment.requestBlockStatus(
      group,
      transfer,
    );
    final previewOnly = workspace.requestUsesUncountedDebt(
      group,
      data.projection,
      transfer,
    );
    final quickKey = (
      data.local.groupId,
      transfer.pocket,
      transfer.debtorId,
      transfer.creditorId,
    );
    Future<OpenSettlementRequest?> revalidate() async {
      final member = await workspace.currentMember(group);
      final latest = await workspace.project(group);
      if (!mounted || _group != group || !isOpen() || member != data.me) {
        throw const SettlementRequestChanged();
      }
      return workspace.checkSettlement(
        latest,
        expectation,
        preview: workspace.repaymentPreview(group, latest),
      );
    }

    Future<void> dismissChanged() async {
      if (!mounted || _group != group || !isOpen()) return;
      dismiss();
      await _refresh();
      if (mounted && _group == group) _feedback(t.settlementChangedError);
    }

    Future<void> recordWithChoice() async {
      final choice = await _chooseRepaymentRequest(
        context,
        data,
        expectation,
        requests,
      );
      if (choice == null || !context.mounted || !isOpen()) return;
      dismiss();
      final remaining = choice.request?.remainingAmount;
      await _recordSheet(
        context,
        data,
        choice,
        initialAmount: remaining != null && remaining < choice.owed
            ? remaining
            : null,
      );
    }

    Future<void> remind() async {
      final OpenSettlementRequest current;
      if (requests.length > 1) {
        final choice = await _chooseRepaymentRequest(
          context,
          data,
          expectation,
          requests,
          allowWithoutRequest: false,
        );
        if (choice?.request == null || !isOpen()) return;
        current = choice!.request!;
      } else {
        try {
          current = (await revalidate())!;
        } on Object {
          await dismissChanged();
          return;
        }
      }
      dismiss();
      if (!context.mounted) return;
      await _openRepaymentRequest(context, data, transfer, request: current);
    }

    return KitSettlementActionCard(
      from: _memberLabel(data, transfer.debtorId),
      to: _memberLabel(data, transfer.creditorId),
      amount: kitAmount(transfer.amount, transfer.pocket),
      transferLabel: _spokenTransfer(context, data, transfer),
      viewerIsPayer: party ? data.me == transfer.debtorId : null,
      recordLabel: t.settlementDetailsBitcoin,
      quickMarkPaidLabel: _quickWrites.contains(quickKey)
          ? t.recordingPayment
          : t.markAsPaid,
      onQuickMarkPaid: _canWrite && party
          ? () {
              if (requests.length > 1) {
                unawaited(recordWithChoice());
                return;
              }
              dismiss();
              unawaited(
                _quickWrite(
                  quickKey,
                  data.local.groupId,
                  (cubit) async {
                    if (!await cubit.record(
                      transfer,
                      transfer.amount,
                      null,
                      pending: true,
                      flushImmediately: () => _backgrounding || !mounted,
                    )) {
                      throw StateError(
                        'The suggestion changed or could not be recorded',
                      );
                    }
                  },
                  t.repaymentRecorded,
                  pending: true,
                  expectation: expectation,
                ),
              );
            }
          : null,
      requestRemaining: request == null || requests.length > 1
          ? null
          : kitAmount(request.remainingAmount, transfer.pocket),
      requestBlocked:
          _canWrite &&
              data.me == transfer.creditorId &&
              request == null &&
              (requestBlockStatus != null || previewOnly)
          ? requestBlockStatus != null
                ? _requestBlockMessage(t, requestBlockStatus)
                : t.repaymentRequestWaitForBalance
          : null,
      onRequest:
          _canWrite &&
              data.me == transfer.creditorId &&
              request == null &&
              requestBlockStatus == null &&
              !previewOnly
          ? () {
              dismiss();
              unawaited(_openRepaymentRequest(context, data, transfer));
            }
          : null,
      onRecord: _canWrite && party
          ? () async {
              if (requests.length > 1) {
                unawaited(recordWithChoice());
                return;
              }
              try {
                await revalidate();
              } on Object {
                await dismissChanged();
                return;
              }
              dismiss();
              if (context.mounted) {
                await _recordSheet(context, data, expectation);
              }
            }
          : null,
      onReminder: request != null && data.me == transfer.creditorId
          ? () => unawaited(remind())
          : null,
    );
  }

  Future<void> _quickWrite(
    Object key,
    GroupId group,
    Future<void> Function(SettlementCubit) action,
    String message, {
    bool pending = false,
    SettlementExpectation? expectation,
  }) async {
    if (!_quickWrites.add(key)) return;
    final cubit = SettlementCubit(
      workspace,
      group,
      l10n: _t,
      expectation: expectation,
    );
    try {
      await action(cubit);
      if (!pending && mounted && _group == group) {
        await _refresh();
        _feedback(message);
      }
    } on Object {
      if (mounted && _group == group) {
        await _refresh();
        _feedback(_t.settlementChangedError);
      }
    } finally {
      await cubit.close();
      _quickWrites.remove(key);
    }
  }

  Future<void> _recordSheet(
    BuildContext context,
    _GroupData data,
    SettlementExpectation expectation, {
    PendingRepayment? replacing,
    BigInt? initialAmount,
  }) async {
    final transfer = expectation.transfer;
    _feedback(null);
    final t = _l10n(context);
    final cubit = SettlementCubit(
      workspace,
      data.local.groupId,
      l10n: t,
      expectation: expectation,
      replacing: replacing,
    );
    void refreshOffer() =>
        unawaited(cubit.refreshOffer(replacing: replacing != null));
    final writes = workspace.changes
        .where((group) => group == cubit.group)
        .listen((_) => refreshOffer());
    final pending = workspace.pendingRepayment.changes
        .where((draft) => draft.group == cubit.group)
        .listen((_) => refreshOffer());
    _repaymentForms++;
    try {
      await _sheet<void>(
        context,
        (sheet) => _SettlementForm(
          cubit: cubit,
          transfer: transfer,
          other: _memberLabel(
            data,
            data.me == transfer.debtorId
                ? transfer.creditorId
                : transfer.debtorId,
          ),
          viewerIsPayer: data.me == transfer.debtorId,
          canConvert:
              transfer.pocket != Pocket.sats &&
              data.created.accountingPolicy ==
                  AccountingPolicy.twoPocketFiatPreserved,
          bitcoinUnit: _settings.state.bitcoinUnit,
          decimalSeparator: numberSeparatorsForLocale(t.localeName)
              .decimalSeparator,
          onToggleBitcoinUnit: _settings.toggleBitcoinUnit,
          replacing: replacing,
          initialAmount: initialAmount,
          flushImmediately: () => _backgrounding || !mounted,
          requestAction: expectation.withoutRequest
              ? (context, _) => Text(
                  t.repaymentNoLinkedRequest,
                  style: KitTheme.typeOf(context).caption,
                )
              : data.me == transfer.creditorId && replacing == null
              ? (context, owed) {
                  final current = cubit.reviewedRequest;
                  final updated = SuggestedTransfer(
                    debtorId: transfer.debtorId,
                    creditorId: transfer.creditorId,
                    pocket: transfer.pocket,
                    amount: owed,
                  );
                  return StreamBuilder<PendingRepayment>(
                    stream: workspace.pendingRepayment.changes,
                    builder: (context, _) {
                      final projection = _data?.local.groupId == cubit.group
                          ? _data!.projection
                          : data.projection;
                      final blockStatus = workspace.pendingRepayment
                          .requestBlockStatus(cubit.group, updated);
                      final blockedReason = current != null
                          ? null
                          : blockStatus != null
                          ? _requestBlockMessage(t, blockStatus)
                          : workspace.requestUsesUncountedDebt(
                              cubit.group,
                              projection,
                              updated,
                            )
                          ? t.repaymentRequestWaitForBalance
                          : null;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (blockedReason != null)
                            Text(
                              blockedReason,
                              style: KitTheme.typeOf(context).caption,
                            ),
                          if (blockedReason != null) const SizedBox(height: 12),
                          KitTextControl(
                            current == null
                                ? t.repaymentRequestDebt(
                                    _settlementAmountText(
                                      owed,
                                      transfer.pocket,
                                      KitTheme.bitcoinUnitOf(context),
                                      t,
                                    ),
                                    _memberLabel(data, transfer.debtorId),
                                  )
                                : t.repaymentViewRequest,
                            secondary: true,
                            onTap: blockedReason != null || owed <= BigInt.zero
                                ? null
                                : () => _openRepaymentRequest(
                                    context,
                                    data,
                                    updated,
                                    request: current,
                                    recording: cubit,
                                  ),
                          ),
                        ],
                      );
                    },
                  );
                }
              : null,
        ),
        hideWhenCovered: true,
      );
    } finally {
      await writes.cancel();
      await pending.cancel();
      await cubit.close();
      _repaymentForms--;
      _openWaitingInvite();
    }
  }

  Widget _pendingRepaymentNotice(BuildContext context) {
    final owner = workspace.pendingRepayment;
    final group = _group;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _RepaymentBanner(
          owner: owner,
          currentGroup: group,
          onReview: (pending) => _reviewPendingRepayment(context, pending),
        ),
        if (group != null)
          StreamBuilder<GroupId>(
            stream: owner.referenceChanges,
            builder: (context, _) {
              if (!(ModalRoute.of(context)?.isCurrent ?? true) ||
                  !owner.hasPrivateReferenceFailure(group)) {
                return const SizedBox.shrink();
              }
              final t = _l10n(context);
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.settlementSavedWithoutPrivateRef,
                      style: KitTheme.typeOf(context).caption,
                    ),
                    KitTextControl(
                      t.retryPrivateRepaymentReference,
                      padding: EdgeInsets.zero,
                      onTap: () => owner.retryPrivateReference(group),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }

  Future<void> _reviewPendingRepayment(
    BuildContext context,
    PendingRepayment pending,
  ) async {
    if (pending.status == PendingRepaymentStatus.uncertain) {
      if (identical(workspace.pendingRepayment.active, pending)) {
        await workspace.pendingRepayment.flush();
      }
      return;
    }
    if (_group != pending.group) {
      if (_groupTransitionBlocked()) {
        for (final key in _expenseForms) {
          if (key.currentState case final form? when form.hasUnsavedInput) {
            form.widget.cubit.finishBeforeGroupSwitch();
          }
        }
        return;
      }
      final origin = _group;
      final sheets = _groupSheets.toList();
      Navigator.of(context).popUntil((route) => !sheets.contains(route));
      await Future.wait(sheets.map((route) => route.completed));
      if (!mounted ||
          _group != origin ||
          !identical(workspace.pendingRepayment.active, pending)) {
        return;
      }
      if (!await _select(pending.group) || !mounted) return;
      context = this.context;
    }
    final current = _data;
    if (!context.mounted ||
        current == null ||
        current.local.groupId != pending.group ||
        !identical(workspace.pendingRepayment.active, pending) ||
        current.me != pending.actor ||
        !_canWrite) {
      return;
    }
    final old = pending.expectation.transfer;
    final fresh = workspace
        .transfers(current.projection, old.pocket)
        .where(
          (item) =>
              item.debtorId == old.debtorId &&
              item.creditorId == old.creditorId,
        )
        .firstOrNull;
    final oldId = pending.record.requestId;
    final request = pending.expectation.withoutRequest
        ? null
        : workspace.settlementRequest(current.projection, old, id: oldId);
    if (fresh == null ||
        request?.request.requestId != oldId ||
        pending.expectation.disputedSource?.matches(
              current.projection,
              fresh,
            ) ==
            false) {
      _feedback(_t.settlementChangedError);
      return;
    }
    await _recordSheet(
      context,
      current,
      SettlementExpectation(
        transfer: fresh,
        owed: fresh.amount,
        request: request,
        withoutRequest: pending.expectation.withoutRequest,
        disputedSource: pending.expectation.disputedSource,
      ),
      replacing: pending,
    );
  }

  bool _canQuickConfirm(_GroupData data, ProjectedSettlement item) =>
      _canWrite &&
      data.me == item.record.payeeId &&
      data.projection.members[data.me]?.authorXOnlyPubkeyHex !=
          item.op.authorXOnlyPubkeyHex &&
      item.isPosted &&
      item.contestReasonCode == null &&
      item.verificationStatus != VerificationStatus.payeeConfirmed;

  Widget _settlementTile(
    BuildContext context,
    _GroupData data,
    ProjectedSettlement item, {
    bool quickActions = true,
  }) {
    final key = (data.local.groupId, item.op.opId);
    final canConfirm = quickActions && _canQuickConfirm(data, item);
    final t = _l10n(context);
    final state = _settlementStatus(item, t);
    final date = _repaymentDate(context, item.op);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KitAmountRow(
          title:
              '${_memberLabel(data, item.record.payerId)} → ${_memberLabel(data, item.record.payeeId)}',
          label:
              '${t.repaymentBetween(_memberLabel(data, item.record.payerId), _memberLabel(data, item.record.payeeId), kitAmount(item.record.amountDischarged, item.record.pocket).spokenIn(context))} $state.${date == null ? '' : ' $date.'}',
          amount: kitAmount(item.record.amountDischarged, item.record.pocket),
          subtitle: quickActions || date == null ? state : '$state · $date',
          leading: _memberMark(data, item.record.payerId),
          chevron: true,
          onTap: () => unawaited(_settlementDetails(context, data, item)),
        ),
        if (canConfirm)
          KitTextControl(
            t.confirmReceiptAction,
            onTap: _quickWrites.contains(key)
                ? null
                : () => unawaited(
                    _quickWrite(
                      key,
                      data.local.groupId,
                      (cubit) => cubit.confirm(item, actor: data.me),
                      t.receiptConfirmed,
                    ),
                  ),
          ),
      ],
    );
  }

  Future<void> _settlementDetails(
    BuildContext context,
    _GroupData data,
    ProjectedSettlement item,
  ) async {
    final t = _l10n(context);
    final me = data.projection.members[data.me]?.authorXOnlyPubkeyHex;
    final mine = me == item.op.authorXOnlyPubkeyHex;
    // _GroupData.me was verified against the projected author binding.
    final counterparty =
        !mine &&
        me != null &&
        (data.me == item.record.payerId || data.me == item.record.payeeId);
    final contested = item.contestReasonCode != null;
    final active =
        (item.isPosted || contested) &&
        item.verificationStatus != VerificationStatus.payeeConfirmed;
    final hasProof = item.evidence != null;
    final canRecreate =
        _canWrite &&
        contested &&
        !hasProof &&
        (mine || counterparty) &&
        workspace
            .transfers(data.projection, item.record.pocket)
            .any(
              (transfer) =>
                  transfer.debtorId == item.record.payerId &&
                  transfer.creditorId == item.record.payeeId,
            );
    final publicRef =
        data.ops[item.op.opId]?.openings[CommitmentFieldId.onChainRef]?.value ??
        data.ops[item.op.opId]?.openings[CommitmentFieldId.externalRef]?.value;
    final canConfirm =
        _canWrite && active && counterparty && (!contested || hasProof);
    final canWithdraw = _canWrite && active && mine;
    final action = await _sheet<String>(context, (sheet) {
      final type = KitTheme.typeOf(sheet);
      final media = MediaQuery.of(sheet);
      final large =
          media.textScaler.scale(15) > 19.5 || media.size.height < 700;
      final (payer, payee) = (
        _memberLabel(data, item.record.payerId),
        _memberLabel(data, item.record.payeeId),
      );
      final fiatReleased =
          item.record.paidSats != null && item.record.pocket != Pocket.sats;
      final amount = kitAmount(
        item.record.amountDischarged,
        item.record.pocket,
      );
      final bitcoin = fiatReleased
          ? kitAmount(item.record.paidSats!, Pocket.sats)
          : null;
      final released = bitcoin != null && item.isPosted;
      final bitcoinAmount = bitcoin == null
          ? null
          : KitFormattedAmount(
              prefix: '${t.repaymentHistoryPaidBitcoin} ',
              amount: bitcoin,
              style: type.style(17, weight: 700),
            );
      return SizedBox(
        height:
            media.size.height *
            (large
                ? .80
                : contested
                ? .54
                : .48),
        child: ColoredBox(
          color: type.colors.field,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KitSheetHeader(
                title: t.repaymentHistoryDetail,
                onBack: () => Navigator.pop(sheet),
                onDismiss: () => Navigator.pop(sheet),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                  children: [
                    Semantics(
                      label: released
                          ? t.repaymentHistoryReleasedSummary(
                              payer,
                              payee,
                              amount.spokenIn(sheet),
                              bitcoin.spokenIn(sheet),
                            )
                          : t.repaymentBetween(
                              payer,
                              payee,
                              amount.spokenIn(sheet),
                            ),
                      excludeSemantics: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '$payer → $payee',
                            style: type.style(20, weight: 800),
                          ),
                          KitFormattedAmount(
                            prefix: released
                                ? '${t.repaymentHistoryReleasedFiat} '
                                : null,
                            amount: amount,
                            style: type.style(released ? 22 : 34, weight: 800),
                          ),
                          if (released) bitcoinAmount!,
                        ],
                      ),
                    ),
                    if (!released && bitcoinAmount != null) bitcoinAmount,
                    const SizedBox(height: 8),
                    Text(
                      _settlementStatus(item, t),
                      style: type.style(16, weight: 700),
                    ),
                    if (_repaymentDate(sheet, item.op) case final date?)
                      Text(date, style: type.caption),
                    if (contested) ...[
                      const SizedBox(height: 8),
                      Text(
                        hasProof
                            ? (counterparty
                                  ? t.repaymentHistoryDisputeWithProofForViewer
                                  : t.repaymentHistoryDisputeWithProof)
                            : t.repaymentHistoryDisputeWithoutProof,
                        style: type.caption,
                      ),
                    ],
                    if (canRecreate) ...[
                      const SizedBox(height: 12),
                      KitTextControl(
                        t.repaymentNewDeclaration,
                        secondary: true,
                        onTap: () => Navigator.pop(sheet, 'recreate'),
                      ),
                    ],
                    const SizedBox(height: 8),
                    _SheetLoad<String?>(
                      load: () => workspace.privateReference(
                        data.local.groupId,
                        item.op.opId,
                      ),
                      loading: t.loadingReference,
                      error: t.localReferenceReadError,
                      ready: (localRef) {
                        final ref = localRef ?? publicRef;
                        final proof =
                            item.evidence?.verificationStatus ??
                            (ref == null
                                ? VerificationStatus.none
                                : VerificationStatus.unverifiedRef);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              verificationLabel(proof, t),
                              style: type.caption,
                            ),
                            if (ref != null) SelectableText(ref),
                          ],
                        );
                      },
                    ),
                    if (canConfirm && !contested) ...[
                      const SizedBox(height: 12),
                      KitTextControl(
                        t.contestAction,
                        secondary: true,
                        onTap: () => Navigator.pop(sheet, 'contest'),
                      ),
                    ],
                  ],
                ),
              ),
              if (canConfirm || canWithdraw) ...[
                ColoredBox(
                  color: type.colors.hairline,
                  child: const SizedBox(height: 1),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: canConfirm
                      ? KitTextControl(
                          t.confirmReceiptAction,
                          primary: true,
                          onTap: () => Navigator.pop(sheet, 'confirm'),
                        )
                      : KitTextControl(
                          t.repaymentWithdrawMine,
                          onTap: () => Navigator.pop(sheet, 'withdraw'),
                        ),
                ),
              ],
            ],
          ),
        ),
      );
    }, hideWhenCovered: true);
    if (action == null || !context.mounted || _group != data.local.groupId) {
      return;
    }
    if (action == 'withdraw') {
      final confirm = await _listSheet<bool>(
        context,
        t.repaymentWithdrawPrompt,
        (sheet) => [
          Text(t.repaymentWithdrawConsequence),
          const SizedBox(height: 12),
          KitTextControl(
            t.withdrawAction,
            primary: true,
            onTap: () => Navigator.pop(sheet, true),
          ),
          KitTextControl(
            t.undoAction,
            onTap: () => Navigator.pop(sheet, false),
          ),
        ],
      );
      if (confirm != true || !context.mounted || _group != data.local.groupId) {
        return;
      }
    }
    if (action == 'recreate') {
      final group = data.local.groupId;
      final projection = await workspace.project(group);
      final actor = await workspace.boundMember(group, projection);
      if (!context.mounted || _group != group || !_canWrite) return;
      final transfer = workspace
          .transfers(projection, item.record.pocket)
          .where(
            (transfer) =>
                transfer.debtorId == item.record.payerId &&
                transfer.creditorId == item.record.payeeId,
          )
          .firstOrNull;
      final reason = item.contestReasonCode;
      if (transfer == null ||
          actor == null ||
          actor != data.me ||
          me == null ||
          reason == null) {
        _feedback(t.settlementChangedError);
        return;
      }
      final source = DisputedRepaymentSource(
        opId: item.op.opId,
        actor: actor,
        authorPublicKey: me,
        reasonCode: reason,
      );
      if (!source.matches(projection, transfer)) {
        _feedback(t.settlementChangedError);
        return;
      }
      final originalRequest = item.record.requestId;
      final request = originalRequest == null
          ? null
          : workspace.settlementRequest(
              projection,
              transfer,
              id: originalRequest,
            );
      var expectation = SettlementExpectation(
        transfer: transfer,
        owed: transfer.amount,
        request: request,
        withoutRequest: request == null,
        disputedSource: source,
      );
      if (originalRequest != null && request == null) {
        final alternatives = workspace
            .settlementRequests(projection, transfer)
            .toList();
        if (alternatives.isNotEmpty) {
          final chosen = await _chooseRepaymentRequest(
            context,
            data,
            expectation,
            alternatives,
          );
          if (chosen == null) return;
          expectation = chosen;
        }
      }
      if (!context.mounted) return;
      await _recordSheet(
        context,
        data,
        expectation,
        initialAmount: item.record.amountDischarged,
      );
      return;
    }
    if (!_canWrite || data.me == null) return;
    final cubit = SettlementCubit(workspace, data.local.groupId, l10n: t);
    try {
      await switch (action) {
        'confirm' => cubit.confirm(item, actor: data.me),
        'contest' => cubit.contest(item, actor: data.me),
        'withdraw' => cubit.withdraw(item, actor: data.me),
        _ => Future<void>.value(),
      };
    } on SettlementRequestChanged {
      if (mounted && _group == data.local.groupId) {
        _feedback(t.settlementChangedError);
      }
    } on Object {
      if (mounted && _group == data.local.groupId) _feedback(t.actionFailed);
    } finally {
      await cubit.close();
    }
  }
}

class _RepaymentBanner extends StatefulWidget {
  const _RepaymentBanner({
    required this.owner,
    required this.currentGroup,
    required this.onReview,
  });
  final PendingRepaymentOwner owner;
  final GroupId? currentGroup;
  final ValueChanged<PendingRepayment> onReview;

  @override
  State<_RepaymentBanner> createState() => _RepaymentBannerState();
}

class _RepaymentBannerState extends State<_RepaymentBanner> {
  PendingRepayment? _announcing;

  @override
  Widget build(BuildContext context) {
    final current = ModalRoute.of(context)?.isCurrent ?? true;
    return StreamBuilder<PendingRepayment>(
      stream: widget.owner.changes,
      builder: (context, _) {
        final pending = widget.owner.active;
        if (!current || pending == null) {
          _announcing = null;
          return const SizedBox.shrink();
        }
        final t = _l10n(context);
        final awaiting = pending.status == PendingRepaymentStatus.waiting;
        final writing = pending.status == PendingRepaymentStatus.writing;
        final checking = pending.status == PendingRepaymentStatus.checking;
        final uncertain = pending.status == PendingRepaymentStatus.uncertain;
        if (awaiting && widget.owner.takeAnnouncement(pending)) {
          _announcing = pending;
        }
        final amount = _settlementAmountText(
          pending.record.amountDischarged,
          pending.record.pocket,
          KitTheme.bitcoinUnitOf(context),
          t,
        );
        return KitPendingRepaymentBanner(
          key: ValueKey(pending),
          summary: pending.actor == pending.record.payerId
              ? t.pendingRepaymentPaidTo(amount, pending.counterparty)
              : t.pendingRepaymentReceivedFrom(amount, pending.counterparty),
          status: switch (pending.status) {
            PendingRepaymentStatus.writing => t.pendingRepaymentWriting,
            PendingRepaymentStatus.checking => t.pendingRepaymentChecking,
            PendingRepaymentStatus.uncertain => t.pendingRepaymentUncertain,
            PendingRepaymentStatus.needsReview => t.settlementChangedError,
            PendingRepaymentStatus.failed => t.settlementSaveError,
            _ => t.pendingRepaymentWaiting,
          },
          spokenStatus: awaiting ? t.pendingRepaymentUnposted : null,
          group: pending.group != widget.currentGroup
              ? pending.groupTitle
              : null,
          announce: awaiting && identical(_announcing, pending),
          maximum: awaiting ? t.pendingRepaymentMaximum : null,
          remaining: awaiting ? pending.timeLeft : null,
          window: PendingRepaymentOwner.window,
          action: awaiting || writing || checking
              ? null
              : KitTextControl(
                  uncertain
                      ? t.pendingRepaymentCheckAgain
                      : t.pendingRepaymentReview,
                  onTap: () => widget.onReview(pending),
                ),
          undo: pending.canUndo
              ? KitTextControl(
                  t.pendingRepaymentUndo,
                  size: 12,
                  onTap: () => widget.owner.undo(pending),
                )
              : null,
        );
      },
    );
  }
}

String? _repaymentDate(BuildContext context, SignedLedgerOp op) {
  final minute = op.hlc.physicalUtcMinute;
  if (minute.abs() > 144000000000) return null;
  final date = DateTime.fromMillisecondsSinceEpoch(
    minute * 60000,
    isUtc: true,
  ).toLocal();
  return KitTheme.stringsOf(context)
      .formatCalendarDayLabel(date.day, date.month, date.year);
}

String _settlementStatus(ProjectedSettlement item, BagatelleLocalizations t) {
  if (item.contestReasonCode != null) return t.repaymentHistoryContested;
  if (!item.isPosted) return t.settlementWithdrawn;
  return item.verificationStatus == VerificationStatus.payeeConfirmed
      ? t.receiptConfirmed
      : t.repaymentHistoryRecorded;
}

class _SettlementForm extends StatefulWidget {
  const _SettlementForm({
    required this.cubit,
    required this.transfer,
    required this.other,
    required this.viewerIsPayer,
    required this.canConvert,
    required this.bitcoinUnit,
    required this.decimalSeparator,
    required this.onToggleBitcoinUnit,
    required this.replacing,
    required this.initialAmount,
    required this.flushImmediately,
    this.requestAction,
  });
  final SettlementCubit cubit;
  final SuggestedTransfer transfer;
  final String other;
  final bool viewerIsPayer;
  final bool canConvert;
  final BitcoinUnit bitcoinUnit;
  final String decimalSeparator;
  final VoidCallback onToggleBitcoinUnit;
  final PendingRepayment? replacing;
  final BigInt? initialAmount;
  final bool Function() flushImmediately;
  final Widget Function(BuildContext, BigInt)? requestAction;

  @override
  State<_SettlementForm> createState() => _SettlementFormState();
}

class _SettlementFormState extends State<_SettlementForm> {
  PreviousRepaymentProof? _previousProof;
  bool _replacementValid = false;
  bool _paymentChanged = false;

  void _resetPreviousProof() {
    if (_previousProof == PreviousRepaymentProof.replace) {
      widget.cubit.resetEvidenceInspection();
    }
    _previousProof = null;
    _replacementValid = false;
    _paymentChanged = true;
  }

  late final _amount = TextEditingController(
    text: formatAmountDraft(
      widget.replacing?.record.amountDischarged ??
          widget.initialAmount ??
          widget.transfer.amount,
      widget.transfer.pocket,
      bitcoinUnit: widget.bitcoinUnit,
      decimalSeparator: widget.decimalSeparator,
    ),
  );

  @override
  void didUpdateWidget(_SettlementForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.transfer.amount != oldWidget.transfer.amount) {
      widget.cubit.resetOverpaymentConfirmation();
    }
  }

  @override
  void dispose() {
    widget.cubit.endQuotePreview();
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<SettlementCubit, SettlementDraft>(
    bloc: widget.cubit,
    builder: (context, state) {
      final pocket = widget.transfer.pocket;
      final t = _l10n(context);
      final previous = widget.replacing;
      final proofType = switch (previous?.record.evidence) {
        WireLightningEvidence() => t.previousProofLightning,
        CommittedRefEvidence(fieldId: CommitmentFieldId.onChainRef) =>
          t.previousProofSharedReference,
        CommittedRefEvidence() => t.previousProofExternal,
        _ when previous?.privateReference != null =>
          t.previousProofPrivateReference,
        _ => null,
      };
      final proofChoiceError = proofType == null
          ? null
          : switch (_previousProof) {
              null => t.previousProofChoose,
              PreviousRepaymentProof.replace when !_replacementValid =>
                t.previousProofEnterReplacement,
              _ => null,
            };
      final bitcoinUnit = KitTheme.bitcoinUnitOf(context);
      String display(BigInt value) =>
          _settlementAmountText(value, pocket, bitcoinUnit, t);
      final amount = parseAmount(
        _amount.text,
        pocket,
        bitcoinUnit: bitcoinUnit,
      );
      final suggested = state.suggestedAmount ?? widget.transfer.amount;
      final isOverpayment =
          !state.unavailable && amount != null && amount > suggested;
      final remainingDue =
          amount != null && amount > BigInt.zero && amount < suggested
          ? kitAmount(suggested - amount, pocket)
          : null;
      final overpayment = isOverpayment
          ? kitAmount(amount - suggested, pocket)
          : null;
      final quote = widget.cubit.quoteFor(pocket, amount);
      BigInt? sats;
      String? rangeError;
      if (amount != null && quote != null) {
        try {
          sats =
              widget.cubit.lockedSats(pocket, amount) ??
              quote.fiatMinorToSatsExact(amount, fiatDecimals: pocket.decimals);
        } on RangeError {
          rangeError = t.repaymentConversionOutOfRange;
        }
      }
      final media = MediaQuery.of(context);
      final large =
          media.textScaler.scale(15) > 20 ||
          media.size.height < 700 ||
          media.viewInsets.bottom > 0;
      final adjustment = isOverpayment
          ? t.repaymentExcessBeforeRecalculation(display(amount - suggested))
          : remainingDue != null
          ? t.repaymentRemainingBeforeRecalculation(
              display(suggested - amount!),
            )
          : null;
      return SizedBox(
        height:
            media.size.height *
            (large
                ? 0.91
                : adjustment == null
                ? 0.68
                : 0.72),
        child: KitSettlementRecordSheet(
          transfer: widget.other,
          recordLabel: state.changedSats != null && state.bitcoin
              ? t.repaymentApproveNewSats(
                  quotedSatsDigits(state.changedSats!.updated, t),
                )
              : t.repaymentRecordAction,
          presentation: (
            title: t.repaymentTitle,
            headline: widget.viewerIsPayer
                ? t.repaymentPaidTo(
                    display(amount ?? BigInt.zero),
                    widget.other,
                  )
                : t.repaymentReceivedFrom(
                    display(amount ?? BigInt.zero),
                    widget.other,
                  ),
            debt: amount != suggested || state.needsDebtConsent
                ? t.repaymentCurrentDebt(display(suggested))
                : null,
            amountLabel: widget.viewerIsPayer
                ? t.repaymentAmountPaid
                : t.repaymentAmountReceived,
            help: t.repaymentNoMoneySent,
            adjustment: adjustment,
            numericConsent: state.unavailable
                ? null
                : isOverpayment
                ? t.repaymentConfirmExcess(display(amount - suggested))
                : state.needsDebtConsent
                ? t.repaymentConfirmChangedDebt(display(suggested))
                : null,
            consentGiven:
                isOverpayment &&
                state.overpaymentConfirmed &&
                !state.needsDebtConsent,
            confirmConsent: () {
              if (isOverpayment) {
                widget.cubit.setOverpaymentConfirmed(
                  !state.overpaymentConfirmed,
                );
              }
              if (state.needsDebtConsent) widget.cubit.confirmUpdatedDebt();
            },
            evidence: t.repaymentEvidence,
            secondaryAction: state.unavailable
                ? null
                : widget.requestAction?.call(context, suggested),
          ),
          amount: kitAmount(amount ?? BigInt.zero, pocket),
          viewerIsPayer: widget.viewerIsPayer,
          expectedPaymentHashHex: state.expectedPaymentHashHex,
          remainingDue: remainingDue,
          overpayment: overpayment,
          overpaymentConfirmed: state.overpaymentConfirmed,
          onOverpaymentConfirmedChanged: widget.cubit.setOverpaymentConfirmed,
          onDismiss: () => Navigator.pop(context),
          previousEvidence: proofType == null
              ? null
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(switch (_previousProof) {
                      PreviousRepaymentProof.keep => t.previousProofKept(
                        proofType,
                      ),
                      PreviousRepaymentProof.replace =>
                        t.previousProofWillReplace,
                      PreviousRepaymentProof.remove =>
                        t.previousProofWillRemove,
                      null => t.previousProofType(proofType),
                    }, style: KitTheme.typeOf(context).caption),
                    if (_paymentChanged && _previousProof == null) ...[
                      const SizedBox(height: 8),
                      Text(
                        t.previousProofPaymentChanged,
                        style: KitTheme.typeOf(context).caption,
                      ),
                    ],
                    Wrap(
                      spacing: 12,
                      children: [
                        for (final (choice, label) in [
                          (PreviousRepaymentProof.keep, t.previousProofKeep),
                          (
                            PreviousRepaymentProof.replace,
                            t.previousProofReplace,
                          ),
                          (
                            PreviousRepaymentProof.remove,
                            t.previousProofRemove,
                          ),
                        ])
                          KitTextControl(
                            label,
                            selected: _previousProof == choice,
                            padding: EdgeInsets.zero,
                            alignment: Alignment.centerLeft,
                            onTap: () {
                              if (_previousProof == choice) return;
                              if (_previousProof ==
                                  PreviousRepaymentProof.replace) {
                                widget.cubit.resetEvidenceInspection();
                              }
                              setState(() {
                                _previousProof = choice;
                                _replacementValid = false;
                              });
                            },
                          ),
                      ],
                    ),
                  ],
                ),
          replacementEvidenceLabel:
              _previousProof == PreviousRepaymentProof.replace
              ? t.previousProofNew
              : null,
          onRecord: (evidence) async {
            if (amount == null) return;
            final ok = await widget.cubit.record(
              widget.transfer,
              amount,
              evidence,
              pending: true,
              replacing: widget.replacing,
              previousProof: _previousProof,
              flushImmediately: widget.flushImmediately,
            );
            if (context.mounted && ok) {
              Navigator.pop(context);
            }
          },
          amountController: _amount,
          onAmountChanged: (_) {
            unawaited(
              widget.cubit.amountChanged(
                pocket: pocket,
                amount: parseAmount(
                  _amount.text,
                  pocket,
                  bitcoinUnit: bitcoinUnit,
                ),
              ),
            );
            setState(_resetPreviousProof);
          },
          onUseBitcoin: widget.canConvert
              ? (enabled) {
                  if (state.bitcoin == enabled &&
                      (!enabled || quote != null || state.rateLoading)) {
                    return;
                  }
                  if (state.bitcoin != enabled) setState(_resetPreviousProof);
                  unawaited(
                    widget.cubit.convert(enabled, pocket, amount: amount),
                  );
                }
              : null,
          onToggleBitcoinUnit: pocket == Pocket.sats
              ? () {
                  final next = bitcoinUnit == BitcoinUnit.sats
                      ? BitcoinUnit.btc
                      : BitcoinUnit.sats;
                  _amount.text = convertBitcoinDraft(
                    _amount.text,
                    from: bitcoinUnit,
                    to: next,
                    decimalSeparator: widget.decimalSeparator,
                  );
                  widget.onToggleBitcoinUnit();
                }
              : null,
          useBitcoin: state.bitcoin,
          busy: state.busy,
          nowQuote: sats == null ? null : kitAmount(sats, Pocket.sats),
          quoteLocked: state.rateLocked && quote != null,
          quoteLoading: state.rateLoading,
          recordStatus:
              state.bitcoin &&
                  amount != null &&
                  quote == null &&
                  !state.rateLoading
              ? t.currentRateUnavailable
              : rangeError != null ||
                    state.unavailable ||
                    state.needsDebtConsent
              ? null
              : state.changedSats != null
              ? state.status
              : state.evidenceStatus ?? state.status,
          onEvidenceChanged: (input) {
            if (_previousProof == PreviousRepaymentProof.replace) {
              setState(
                () => _replacementValid = widget.cubit.isValidEvidence(input),
              );
            }
            widget.cubit.inspectEvidence(input);
          },
          canRecord:
              amount != null &&
              !state.busy &&
              !state.needsDebtConsent &&
              !state.unavailable &&
              proofChoiceError == null &&
              (!isOverpayment || state.overpaymentConfirmed) &&
              (!state.bitcoin || (sats != null && sats > BigInt.zero)),
          recordError:
              rangeError ??
              (state.unavailable || state.needsDebtConsent && !isOverpayment
                  ? t.settlementChangedError
                  : amount == null
                  ? t.invalidAmount
                  : isOverpayment && !state.overpaymentConfirmed
                  ? t.repaymentConfirmExcessFirst
                  : proofChoiceError ?? t.waitForValidRate),
        ),
      );
    },
  );
}
