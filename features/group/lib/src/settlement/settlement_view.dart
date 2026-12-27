part of '../group_screen.dart';

extension _SettlementView on _GroupScreenState {
  Widget _transferCard(
    BuildContext context,
    _GroupData data,
    SuggestedTransfer transfer,
  ) {
    final request = SettlementCubit.openRequest(data.projection, transfer);
    final party =
        data.me == transfer.creditorId || data.me == transfer.debtorId;
    final quickKey = (
      data.local.groupId,
      transfer.pocket,
      transfer.debtorId,
      transfer.creditorId,
    );
    return KitSettlementActionCard(
      from: _name(transfer.debtorId),
      to: _name(transfer.creditorId),
      amount: kitAmount(transfer.amount, transfer.pocket),
      viewerIsPayer: party ? data.me == transfer.debtorId : null,
      recordLabel: 'Détails / Bitcoin',
      quickMarkPaidLabel: _quickWrites.contains(quickKey)
          ? 'Enregistrement…'
          : 'Marquer comme payé',
      onQuickMarkPaid: _canWrite && party
          ? () => unawaited(
              _quickWrite(
                quickKey,
                data.local.groupId,
                (cubit) async {
                  final latest = await workspace.project(data.local.groupId);
                  final stillSuggested = workspace
                      .transfers(latest, transfer.pocket)
                      .any(
                        (item) =>
                            item.debtorId == transfer.debtorId &&
                            item.creditorId == transfer.creditorId &&
                            item.amount == transfer.amount,
                      );
                  if (!stillSuggested ||
                      !await cubit.record(transfer, transfer.amount, null)) {
                    throw StateError(
                      'The suggestion changed or could not be recorded',
                    );
                  }
                },
                'Remboursement enregistré',
                optimistic: (data.projection, transfer),
              ),
            )
          : null,
      requestRemaining: request == null
          ? null
          : kitAmount(request.remainingAmount, transfer.pocket),
      onRequest: _canWrite && data.me == transfer.creditorId && request == null
          ? () => unawaited(
              _act(() async {
                final cubit = SettlementCubit(workspace, data.local.groupId);
                try {
                  await cubit.request(transfer);
                } finally {
                  await cubit.close();
                }
              }, done: 'Demande enregistrée · les soldes n’ont pas changé.'),
            )
          : null,
      onRecord: _canWrite && party
          ? () => unawaited(_recordSheet(context, data, transfer))
          : null,
      onReminder: request != null && party
          ? () => unawaited(
              _act(
                () => io.copy(
                  '${_name(transfer.debtorId)} → ${_name(transfer.creditorId)} : '
                  '${kitAmount(request.remainingAmount, transfer.pocket).plainTextFor(_settings.state.bitcoinUnit)} à régler hors Bagatelle.',
                ),
                done: 'Rappel copié.',
              ),
            )
          : null,
    );
  }

  Future<void> _quickWrite(
    Object key,
    GroupId group,
    Future<void> Function(SettlementCubit) action,
    String message, {
    (GroupProjection, SuggestedTransfer)? optimistic,
  }) async {
    if (!_quickWrites.add(key)) return;
    _change(() {
      if (optimistic != null) _pendingTransfers[key] = optimistic;
    });
    final cubit = SettlementCubit(workspace, group);
    try {
      await action(cubit);
      if (mounted && _group == group) {
        await _refresh();
        _feedback(message);
      }
    } on Object {
      if (mounted && _group == group) {
        _feedback('Le règlement a changé ou n’a pas pu être enregistré.');
      }
    } finally {
      await cubit.close();
      _quickWrites.remove(key);
      _change(() => _pendingTransfers.remove(key));
    }
  }

  Future<void> _recordSheet(
    BuildContext context,
    _GroupData data,
    SuggestedTransfer transfer,
  ) async {
    _feedback(null);
    final cubit = SettlementCubit(workspace, data.local.groupId);
    try {
      final message = await _sheet<String>(
        context,
        (sheet) => _SettlementForm(
          cubit: cubit,
          transfer: transfer,
          title: '${_name(transfer.debtorId)} → ${_name(transfer.creditorId)}',
          viewerIsPayer: data.me == transfer.debtorId,
          canConvert:
              transfer.pocket != Pocket.sats &&
              data.created.accountingPolicy ==
                  AccountingPolicy.twoPocketFiatPreserved,
          bitcoinUnit: _settings.state.bitcoinUnit,
          onToggleBitcoinUnit: _settings.toggleBitcoinUnit,
        ),
      );
      if (message != null) {
        await _refresh();
        _feedback(message);
      }
    } finally {
      await cubit.close();
    }
  }

  Widget _settlementTile(
    BuildContext context,
    _GroupData data,
    ProjectedSettlement item,
  ) {
    final key = (data.local.groupId, item.op.opId);
    final canConfirm =
        _canWrite &&
        data.me == item.record.payeeId &&
        data.projection.members[data.me]?.authorXOnlyPubkeyHex !=
            item.op.authorXOnlyPubkeyHex &&
        item.isPosted &&
        item.contestReasonCode == null &&
        item.verificationStatus != VerificationStatus.payeeConfirmed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KitTextControl(
          '${_name(item.record.payerId)} → ${_name(item.record.payeeId)} · ',
          amount: kitAmount(item.record.amountDischarged, item.record.pocket),
          amountSuffix: ' · ${_settlementStatus(item)}',
          onTap: () => unawaited(_settlementDetails(context, data, item)),
        ),
        if (canConfirm)
          KitTextControl(
            'Confirmer réception',
            onTap: _quickWrites.contains(key)
                ? null
                : () => unawaited(
                    _quickWrite(
                      key,
                      data.local.groupId,
                      (cubit) => cubit.confirm(item),
                      'Réception confirmée',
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
    final publicRef =
        data.ops[item.op.opId]?.openings[CommitmentFieldId.onChainRef]?.value ??
        data.ops[item.op.opId]?.openings[CommitmentFieldId.externalRef]?.value;
    final action = await _listSheet<String>(
      context,
      'Règlement',
      (sheet) => [
        Text(_settlementStatus(item)),
        if (contested && !hasProof)
          const Text('À retirer puis recréer avec preuve'),
        _SheetLoad<String?>(
          load: () =>
              workspace.privateReference(data.local.groupId, item.op.opId),
          loading: 'Chargement de la référence…',
          error: 'Impossible de lire la référence locale.',
          ready: (localRef) => switch (localRef ?? publicRef) {
            final ref? => SelectableText(ref),
            null => const SizedBox.shrink(),
          },
        ),
        if (_canWrite && active && counterparty && (!contested || hasProof))
          KitTextControl(
            'Confirmer réception',
            onTap: () => Navigator.pop(sheet, 'confirm'),
          ),
        if (_canWrite && active && counterparty && !contested)
          KitTextControl(
            'Contester',
            onTap: () => Navigator.pop(sheet, 'contest'),
          ),
        if (_canWrite && active && mine)
          KitTextControl(
            'Retirer',
            onTap: () => Navigator.pop(sheet, 'withdraw'),
          ),
      ],
    );
    if (action == null) return;
    final cubit = SettlementCubit(workspace, data.local.groupId);
    try {
      await _act(
        () => switch (action) {
          'confirm' => cubit.confirm(item),
          'contest' => cubit.contest(item),
          _ => cubit.withdraw(item),
        },
      );
    } finally {
      await cubit.close();
    }
  }
}

String _settlementStatus(ProjectedSettlement item) =>
    !item.isPosted && item.contestReasonCode == null
    ? 'Retiré'
    : verificationLabel(item.verificationStatus);

class _SettlementForm extends StatefulWidget {
  const _SettlementForm({
    required this.cubit,
    required this.transfer,
    required this.title,
    required this.viewerIsPayer,
    required this.canConvert,
    required this.bitcoinUnit,
    required this.onToggleBitcoinUnit,
  });
  final SettlementCubit cubit;
  final SuggestedTransfer transfer;
  final String title;
  final bool viewerIsPayer;
  final bool canConvert;
  final BitcoinUnit bitcoinUnit;
  final VoidCallback onToggleBitcoinUnit;

  @override
  State<_SettlementForm> createState() => _SettlementFormState();
}

class _SettlementFormState extends State<_SettlementForm> {
  late final _amount = TextEditingController(
    text: formatAmountDraft(
      widget.transfer.amount,
      widget.transfer.pocket,
      bitcoinUnit: widget.bitcoinUnit,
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
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<SettlementCubit, SettlementDraft>(
        bloc: widget.cubit,
        builder: (context, state) {
          final pocket = widget.transfer.pocket;
          final bitcoinUnit = KitTheme.bitcoinUnitOf(context);
          final amount = parseAmount(
            _amount.text,
            pocket,
            bitcoinUnit: bitcoinUnit,
          );
          final suggested = state.suggestedAmount ?? widget.transfer.amount;
          final isOverpayment = amount != null && amount > suggested;
          final remainingDue =
              amount != null && amount > BigInt.zero && amount < suggested
              ? kitAmount(suggested - amount, pocket)
              : null;
          final overpayment = isOverpayment
              ? kitAmount(amount - suggested, pocket, signed: true)
              : null;
          final sats = amount == null
              ? null
              : state.rate?.fiatMinorToSatsExact(
                  amount,
                  fiatDecimals: pocket.decimals,
                );
          return SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.86,
            child: KitSettlementRecordSheet(
              transfer: widget.title,
              amount: kitAmount(amount ?? BigInt.zero, pocket),
              viewerIsPayer: widget.viewerIsPayer,
              expectedPaymentHashHex: state.expectedPaymentHashHex,
              remainingDue: remainingDue,
              overpayment: overpayment,
              overpaymentConfirmed: state.overpaymentConfirmed,
              onOverpaymentConfirmedChanged:
                  widget.cubit.setOverpaymentConfirmed,
              onDismiss: () => Navigator.pop(context),
              onRecord: (evidence) async {
                if (amount == null) return;
                final ok = await widget.cubit.record(
                  widget.transfer,
                  amount,
                  evidence,
                );
                if (context.mounted && ok) {
                  Navigator.pop(
                    context,
                    widget.cubit.state.warning ?? 'Règlement enregistré.',
                  );
                }
              },
              amountController: _amount,
              onAmountChanged: (_) {
                widget.cubit.resetOverpaymentConfirmation();
                setState(() {});
              },
              onUseBitcoin: widget.canConvert
                  ? (enabled) =>
                        unawaited(widget.cubit.convert(enabled, pocket))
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
                      );
                      widget.onToggleBitcoinUnit();
                    }
                  : null,
              useBitcoin: state.bitcoin,
              busy: state.busy,
              nowQuote: sats == null ? null : kitAmount(sats, Pocket.sats),
              recordStatus: state.status,
              onEvidenceChanged: widget.cubit.inspectEvidence,
              canRecord:
                  amount != null &&
                  !state.busy &&
                  (!isOverpayment || state.overpaymentConfirmed) &&
                  (!state.bitcoin || (sats != null && sats > BigInt.zero)),
              recordError: amount == null
                  ? 'Saisis un montant valide.'
                  : isOverpayment && !state.overpaymentConfirmed
                  ? 'Confirme le sur-paiement avant d’enregistrer.'
                  : 'Attends un taux de conversion valide.',
            ),
          );
        },
      );
}
