import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:flutter/widgets.dart';
import 'package:kit/kit.dart';
import 'package:ledger/ledger.dart';
import 'package:pay/pay.dart';
import 'package:primitives/primitives.dart';

import '../amounts.dart';
import '../l10n/app_localizations.dart';
import '../workspace.dart';

enum PreviousRepaymentProof { keep, replace, remove }

typedef SettlementDraft = ({
  RateSnapshot? rate,
  bool rateLocked,
  bool rateLoading,
  bool bitcoin,
  bool busy,
  bool recorded,
  bool overpaymentConfirmed,
  bool needsDebtConsent,
  bool unavailable,
  BigInt? suggestedAmount,
  String? status,
  String? warning,
  String? expectedPaymentHashHex,
  String? evidenceStatus,
  ({BigInt old, BigInt updated})? changedSats,
});

typedef _LiveQuote = ({RateSnapshot rate, DateTime expiresAt});

final class SettlementCubit extends Cubit<SettlementDraft> {
  SettlementCubit(
    this.workspace,
    this.group, {
    BagatelleLocalizations? l10n,
    this.expectation,
    PendingRepayment? replacing,
  }) : _replacing = replacing,
       _l10n = l10n ?? lookupBagatelleLocalizations(const Locale('fr')),
       super((
         rate: replacing?.record.settlementRate,
         rateLocked: replacing?.record.settlementRate != null,
         rateLoading: false,
         bitcoin: replacing?.record.settlementRate != null,
         busy: false,
         recorded: false,
         overpaymentConfirmed: false,
         needsDebtConsent:
             replacing != null &&
             expectation != null &&
             (replacing.expectation.owed != expectation.owed ||
                 replacing.expectation.request?.op.opId !=
                     expectation.request?.op.opId ||
                 replacing.expectation.request?.remainingAmount !=
                     expectation.request?.remainingAmount),
         unavailable: false,
         suggestedAmount: null,
         status: null,
         warning: null,
         expectedPaymentHashHex: null,
         evidenceStatus: null,
         changedSats: null,
       ));

  final GroupWorkspace workspace;
  final GroupId group;
  final SettlementExpectation? expectation;
  final BagatelleLocalizations _l10n;
  final PendingRepayment? _replacing;
  OpenSettlementRequest? _reviewedRequest;
  Timer? _quoteTimer;
  DateTime? _quoteExpiry;
  int _quoteRequest = 0;
  bool _quotePreviewActive = true;

  void _update({
    RateSnapshot? rate,
    bool clearRate = false,
    bool? rateLocked,
    bool? rateLoading,
    bool? bitcoin,
    bool? busy,
    bool? recorded,
    bool? overpaymentConfirmed,
    bool? needsDebtConsent,
    bool? unavailable,
    BigInt? suggestedAmount,
    String? status,
    String? warning,
    String? expectedPaymentHashHex,
    bool clearPaymentHash = false,
    String? evidenceStatus,
    bool clearEvidenceStatus = false,
    ({BigInt old, BigInt updated})? changedSats,
    bool clearChangedSats = false,
  }) {
    if (!isClosed) {
      emit((
        rate: clearRate ? null : rate ?? state.rate,
        rateLocked: rateLocked ?? state.rateLocked,
        rateLoading: rateLoading ?? state.rateLoading,
        bitcoin: bitcoin ?? state.bitcoin,
        busy: busy ?? state.busy,
        recorded: recorded ?? state.recorded,
        overpaymentConfirmed:
            overpaymentConfirmed ?? state.overpaymentConfirmed,
        needsDebtConsent: needsDebtConsent ?? state.needsDebtConsent,
        unavailable: unavailable ?? state.unavailable,
        suggestedAmount: suggestedAmount ?? state.suggestedAmount,
        status: status,
        warning: warning ?? state.warning,
        expectedPaymentHashHex: clearPaymentHash
            ? null
            : expectedPaymentHashHex ?? state.expectedPaymentHashHex,
        evidenceStatus: clearEvidenceStatus
            ? null
            : evidenceStatus ?? state.evidenceStatus,
        changedSats: clearChangedSats ? null : changedSats ?? state.changedSats,
      ));
    }
  }

  void setOverpaymentConfirmed(bool confirmed) =>
      _update(overpaymentConfirmed: confirmed, status: state.status);

  void resetOverpaymentConfirmation() {
    if (state.overpaymentConfirmed) {
      _update(overpaymentConfirmed: false, status: state.status);
    }
  }

  void confirmUpdatedDebt() =>
      _update(needsDebtConsent: false, status: state.status);

  Future<void> refreshOffer({required bool replacing}) async {
    final expected = expectation;
    if (expected == null || state.busy || state.recorded) return;
    final projection = await workspace.project(group);
    if (isClosed || state.busy || state.recorded) return;
    final transfer = expected.transfer;
    final preview = replacing
        ? null
        : workspace.repaymentPreview(group, projection);
    final offered = replacing
        ? workspace.transfers(projection, transfer.pocket)
        : workspace.offeredTransfers(group, projection, transfer.pocket);
    final fresh = offered
        .where(
          (item) =>
              item.debtorId == transfer.debtorId &&
              item.creditorId == transfer.creditorId,
        )
        .firstOrNull;
    final priorRequest = _reviewedRequest ?? expected.request;
    final request = expected.withoutRequest
        ? null
        : workspace.settlementRequest(
            projection,
            transfer,
            id: priorRequest?.request.requestId,
            preview: preview,
          );
    final unavailable =
        fresh == null ||
        priorRequest?.op.opId != request?.op.opId ||
        expected.disputedSource?.matches(projection, transfer) == false;
    final owed = fresh?.amount ?? BigInt.zero;
    if (unavailable == state.unavailable &&
        owed == (state.suggestedAmount ?? expected.owed) &&
        request?.remainingAmount == priorRequest?.remainingAmount) {
      return;
    }
    if (!unavailable) _reviewedRequest = request;
    _update(
      suggestedAmount: owed,
      overpaymentConfirmed: false,
      needsDebtConsent: true,
      unavailable: unavailable,
      status: _l10n.settlementChangedError,
    );
  }

  Future<void> convert(bool enabled, Pocket pocket, {BigInt? amount}) async {
    if (state.busy) return;
    if (!enabled) {
      _resetQuote();
      _update(
        bitcoin: false,
        clearRate: true,
        rateLocked: false,
        rateLoading: false,
        clearChangedSats: true,
      );
      return;
    }
    await _refreshQuote(pocket, amount);
  }

  Future<void> amountChanged({Pocket? pocket, BigInt? amount}) async {
    _update(
      status: state.changedSats != null ? null : state.status,
      overpaymentConfirmed: false,
      clearChangedSats: true,
    );
    if (state.bitcoin && pocket != null) await _refreshQuote(pocket, amount);
  }

  SettlementRecorded? _lockedRecord(Pocket pocket, BigInt? amount) {
    final record = _replacing?.record;
    return record != null &&
            record.pocket == pocket &&
            record.amountDischarged == amount &&
            record.settlementRate != null
        ? record
        : null;
  }

  RateSnapshot? quoteFor(Pocket pocket, BigInt? amount) {
    if (!state.bitcoin || amount == null) return null;
    if (state.rateLocked) return _lockedRecord(pocket, amount)?.settlementRate;
    return _quoteExpiry?.isAfter(workspace.clock()) == true ? state.rate : null;
  }

  BigInt? lockedSats(Pocket pocket, BigInt? amount) =>
      state.bitcoin && state.rateLocked
      ? _lockedRecord(pocket, amount)?.paidSats
      : null;

  void _resetQuote() {
    _quoteRequest++;
    _quoteTimer?.cancel();
    _quoteExpiry = null;
  }

  Future<void> _refreshQuote(Pocket pocket, BigInt? amount) async {
    _resetQuote();
    final request = _quoteRequest;
    final locked = _lockedRecord(pocket, amount);
    _update(
      bitcoin: true,
      rate: locked?.settlementRate,
      clearRate: locked == null,
      rateLocked: locked != null,
      rateLoading: locked == null,
      clearChangedSats: true,
    );
    if (locked != null) return;
    final quote = await _finalizedSpot(pocket);
    if (isClosed || !_quotePreviewActive || request != _quoteRequest) return;
    if (quote == null || !_setLiveQuote(quote)) _dropUnavailableQuote();
  }

  bool _setLiveQuote(_LiveQuote quote) {
    final remaining = quote.expiresAt.difference(workspace.clock());
    if (remaining <= Duration.zero) return false;
    _quoteTimer?.cancel();
    _quoteExpiry = quote.expiresAt;
    if (_quotePreviewActive) {
      _quoteTimer = Timer(remaining, _dropUnavailableQuote);
    }
    _update(rate: quote.rate, rateLoading: false);
    return true;
  }

  void _dropUnavailableQuote() {
    _resetQuote();
    _update(
      clearRate: true,
      rateLoading: false,
      clearChangedSats: true,
      status: _l10n.currentRateUnavailable,
    );
  }

  void endQuotePreview() {
    _quotePreviewActive = false;
    _quoteTimer?.cancel();
  }

  @override
  Future<void> close() {
    _resetQuote();
    return super.close();
  }

  Future<_LiveQuote?> _finalizedSpot(Pocket pocket) async {
    try {
      // The workspace resolver applies the pricer's spot freshness policy,
      // including age, cache expiry, and provisional offline fallback.
      final rate = await workspace
          .spotQuote(pocket.currency)
          .timeout(const Duration(seconds: 5));
      if (rate == null || rate.finality != RateFinality.finalized) return null;
      final cacheExpiry = workspace.spotQuoteCacheExpiry;
      final expiresAt = cacheExpiry == null
          ? rate.observedAtUtc.add(const Duration(minutes: 30))
          : cacheExpiry(pocket.currency);
      if (expiresAt == null || !expiresAt.isAfter(workspace.clock())) {
        return null;
      }
      return (rate: rate, expiresAt: expiresAt);
    } on Object {
      return null;
    }
  }

  void inspectEvidence(KitEvidenceInput? input) {
    if (input == null) {
      _update(status: state.status, clearEvidenceStatus: true);
      return;
    }
    if (input.kind != KitEvidenceKind.lightning) {
      resetEvidenceInspection();
      return;
    }
    try {
      final evidence = lightning(input.text, workspace.clock(), l10n: _l10n);
      _update(
        // Only a reference entered on this sheet belongs to this settlement.
        expectedPaymentHashHex: evidence.paymentHash,
        status: state.status,
        evidenceStatus: evidence.hasMatchingPreimage
            ? verificationLabel(VerificationStatus.preimageVerified, _l10n)
            : _l10n.paymentHashUnverified,
      );
    } on FormatException catch (e) {
      _update(
        status: state.status,
        evidenceStatus: e.message.isEmpty
            ? _l10n.invalidLightningProof
            : e.message,
      );
    }
  }

  void resetEvidenceInspection() => _update(
    status: state.status,
    clearPaymentHash: true,
    clearEvidenceStatus: true,
  );

  bool isValidEvidence(KitEvidenceInput? input) {
    if (input == null || input.text.trim().isEmpty) return false;
    try {
      switch (input.kind) {
        case KitEvidenceKind.lightning:
          lightning(input.text, workspace.clock(), l10n: _l10n);
        case KitEvidenceKind.onChainReference:
          onChain(input.text, l10n: _l10n);
        case KitEvidenceKind.externalReference:
          return FieldOpening.isAllowedValue(input.text);
      }
      return true;
    } on FormatException {
      return false;
    }
  }

  Future<String> request(SuggestedTransfer transfer) async {
    workspace.pendingRepayment.guardRequest(group, transfer);
    final member = await workspace.currentMember(group);
    if (member != transfer.creditorId) {
      throw StateError('Only the creditor can request');
    }
    final id = encodeLowerHex(randomBytes(16));
    await workspace.append(
      group,
      SettlementRequested(
        requestId: id,
        creditorId: transfer.creditorId,
        debtorId: transfer.debtorId,
        pocket: transfer.pocket,
        amount: transfer.amount,
      ),
      settlementExpectation: SettlementExpectation(
        transfer: transfer,
        owed: transfer.amount,
        request: null,
      ),
    );
    return id;
  }

  void reviewKnownRequest(OpenSettlementRequest request) {
    _reviewedRequest = request;
    _update(unavailable: false, overpaymentConfirmed: false);
  }

  OpenSettlementRequest? get reviewedRequest =>
      _reviewedRequest ?? expectation?.request;

  Future<bool> record(
    SuggestedTransfer transfer,
    BigInt amount,
    KitEvidenceInput? input, {
    bool pending = false,
    PendingRepayment? replacing,
    PreviousRepaymentProof? previousProof,
    bool Function()? flushImmediately,
  }) async {
    if (replacing?.hasProof == true) {
      if (previousProof == null ||
          (previousProof == PreviousRepaymentProof.replace
              ? !isValidEvidence(input)
              : input != null)) {
        return false;
      }
    }
    if (!pending) {
      return _record(
        transfer,
        amount,
        input,
        replacing: replacing,
        previousProof: previousProof,
      );
    }
    final preparation = workspace.pendingRepayment.prepare(
      (stage) => _record(
        transfer,
        amount,
        input,
        stage: stage,
        replacing: replacing,
        previousProof: previousProof,
        flushImmediately: flushImmediately,
      ),
    );
    if (preparation != null) return preparation;
    if (!state.busy) _update(status: _l10n.pendingRepaymentFinishFirst);
    return false;
  }

  Future<bool> _record(
    SuggestedTransfer transfer,
    BigInt amount,
    KitEvidenceInput? input, {
    RepaymentStage? stage,
    PendingRepayment? replacing,
    PreviousRepaymentProof? previousProof,
    bool Function()? flushImmediately,
  }) async {
    final pending = stage != null;
    final useBitcoin = state.bitcoin;
    final quoteRequest = _quoteRequest;
    final quote = quoteFor(transfer.pocket, amount);
    final locked = useBitcoin ? _lockedRecord(transfer.pocket, amount) : null;
    if (state.busy ||
        state.recorded ||
        state.unavailable ||
        state.needsDebtConsent ||
        (useBitcoin && quote == null)) {
      return false;
    }
    final suggested = state.suggestedAmount ?? transfer.amount;
    final confirmed = state.overpaymentConfirmed;
    if (amount > suggested && !confirmed) {
      _update(status: _l10n.confirmOverpayment);
      return false;
    }
    _update(busy: true, clearChangedSats: true);
    final SignedLedgerOp op;
    String? local;
    try {
      final me = await workspace.currentMember(group);
      if (me != transfer.debtorId && me != transfer.creditorId) {
        throw FormatException(_l10n.onlySettlementParties);
      }
      final disputedSource = expectation?.disputedSource;
      if (disputedSource != null && disputedSource.actor != me) {
        throw const SettlementRequestChanged();
      }
      final projection = await workspace.project(group);
      final preview = pending && replacing == null
          ? workspace.repaymentPreview(group, projection)
          : null;
      final reviewed = SettlementExpectation(
        transfer: transfer,
        owed: suggested,
        withoutRequest: expectation?.withoutRequest ?? false,
        disputedSource: disputedSource,
        request: expectation == null
            ? workspace.settlementRequest(
                projection,
                transfer,
                preview: preview,
              )
            : _reviewedRequest ?? expectation!.request,
      );
      final request = workspace
          .checkSettlement(projection, reviewed, preview: preview)
          ?.request;
      RateSnapshot? rate;
      BigInt? paidSats;
      if (locked != null) {
        rate = locked.settlementRate;
        paidSats = locked.paidSats;
      } else if (useBitcoin) {
        final fresh = await _finalizedSpot(transfer.pocket);
        if (quoteRequest != _quoteRequest) {
          _update(busy: false, status: state.status);
          return false;
        }
        if (fresh == null) {
          _dropUnavailableQuote();
          _update(busy: false, status: state.status);
          return false;
        }
        rate = fresh.rate;
        final decimals = transfer.pocket.decimals;
        final BigInt updated;
        try {
          updated = rate.fiatMinorToSatsExact(amount, fiatDecimals: decimals);
        } on RangeError {
          if (!_setLiveQuote(fresh)) _dropUnavailableQuote();
          _update(busy: false, status: _l10n.repaymentConversionOutOfRange);
          return false;
        }
        final old = quote!.fiatMinorToSatsExact(amount, fiatDecimals: decimals);
        if (updated != old) {
          // The next explicit action approves the newly displayed amount.
          if (!_setLiveQuote(fresh)) {
            _dropUnavailableQuote();
            _update(busy: false, status: state.status);
            return false;
          }
          _update(
            busy: false,
            overpaymentConfirmed: false,
            changedSats: (old: old, updated: updated),
            status: _l10n.repaymentRateChanged(
              quotedSatsDigits(updated, _l10n),
              quotedSatsDigits(old, _l10n),
            ),
          );
          return false;
        }
        paidSats = updated;
      }
      final retained = previousProof == PreviousRepaymentProof.keep
          ? replacing
          : null;
      FieldOpening? opening = retained?.opening;
      WirePaymentEvidence? evidence = retained?.record.evidence;
      local = retained?.privateReference;
      if (input case KitEvidenceInput(
        :final kind,
        :final text,
        :final shareTxid,
      )) {
        opening = null;
        evidence = null;
        local = null;
        switch (kind) {
          case KitEvidenceKind.lightning:
            evidence = lightning(text, workspace.clock(), l10n: _l10n);
          case KitEvidenceKind.onChainReference:
            final ref = onChain(text, l10n: _l10n);
            final canonical =
                '${ref.txid}${ref.vout == null ? '' : ':${ref.vout}'}';
            if (shareTxid) {
              opening = FieldOpening.fresh(
                fieldId: CommitmentFieldId.onChainRef,
                value: canonical,
              );
              evidence = CommittedRefEvidence(
                fieldId: opening.fieldId,
                commitmentHex: await CommitmentManager.computeCommitmentHex(
                  opening,
                ),
                network: ref.network,
              );
            } else {
              local = canonical;
            }
          case KitEvidenceKind.externalReference:
            final ref = ExternalRefEvidence(note: text);
            opening = FieldOpening.fresh(
              fieldId: CommitmentFieldId.externalRef,
              value: ref.note,
            );
            evidence = CommittedRefEvidence(
              fieldId: opening.fieldId,
              commitmentHex: await CommitmentManager.computeCommitmentHex(
                opening,
              ),
            );
        }
      }
      final payload = SettlementRecorded(
        settlementId:
            replacing?.record.settlementId ?? encodeLowerHex(randomBytes(16)),
        payerId: transfer.debtorId,
        payeeId: transfer.creditorId,
        pocket: transfer.pocket,
        amountDischarged: amount,
        paidSats: paidSats,
        settlementRate: rate,
        evidence: evidence,
        requestId: request?.requestId,
      );
      if (stage != null) {
        final staged = await stage(
          PendingRepayment(
            group: group,
            actor: me!,
            expectation: reviewed,
            record: payload,
            opening: opening,
            privateReference: local,
          ),
          replacing: replacing,
          flushImmediately: flushImmediately?.call() ?? false,
        );
        _update(
          busy: false,
          recorded: staged,
          status: staged ? null : _l10n.pendingRepaymentFinishFirst,
        );
        return staged;
      }
      op = await workspace.append(
        group,
        payload,
        openings: {?opening?.fieldId: ?opening},
        settlementExpectation: reviewed,
      );
    } on SettlementDebtChanged catch (e) {
      _update(
        busy: false,
        suggestedAmount: e.owed,
        overpaymentConfirmed: false,
        needsDebtConsent: pending,
        unavailable: pending && e.owed == BigInt.zero,
        status: _l10n.settlementChangedError,
      );
      return false;
    } on SettlementRequestChanged {
      _update(
        busy: false,
        overpaymentConfirmed: false,
        unavailable: pending,
        status: _l10n.settlementChangedError,
      );
      return false;
    } on FormatException catch (e) {
      _update(busy: false, status: e.message);
      return false;
    } on Object {
      _update(busy: false, status: _l10n.settlementSaveError);
      return false;
    }
    await _finishRecording(op.opId, local);
    return true;
  }

  Future<void> _finishRecording(OpId opId, String? local) async {
    _update(recorded: true);
    String? warning;
    if (local != null &&
        !await workspace.pendingRepayment.savePrivateReference(
          group,
          opId,
          local,
        )) {
      warning = _l10n.settlementSavedWithoutPrivateRef;
    }
    _update(busy: false, warning: warning);
  }

  Future<void> confirm(ProjectedSettlement item, {MemberId? actor}) =>
      workspace.applySettlementAction(
        group,
        item,
        SettlementAction.confirm,
        expectedActor: actor,
      );

  Future<void> contest(ProjectedSettlement item, {MemberId? actor}) =>
      workspace.applySettlementAction(
        group,
        item,
        SettlementAction.contest,
        expectedActor: actor,
      );

  Future<void> withdraw(ProjectedSettlement item, {MemberId? actor}) =>
      workspace.applySettlementAction(
        group,
        item,
        SettlementAction.withdraw,
        expectedActor: actor,
      );
}

WireLightningEvidence lightning(
  String text,
  DateTime now, {
  BagatelleLocalizations? l10n,
}) {
  final t = l10n ?? lookupBagatelleLocalizations(const Locale('fr'));
  final parts = text.trim().split(RegExp(r'\s+'));
  if (parts.length > 2) {
    throw FormatException(t.lightningInputFormat);
  }
  final raw = parts.first.toLowerCase();
  final preimage = parts.length == 2 ? parts.last.toLowerCase() : null;
  final hex = RegExp(r'^[0-9a-f]{64}$');
  if (preimage != null && !hex.hasMatch(preimage)) {
    throw FormatException(t.preimageHexError);
  }
  var hash = raw;
  BigInt? amount;
  if (!hex.hasMatch(raw)) {
    final parsed = const Bolt11PasteExtractor().extract(raw, now: now);
    if (parsed.paymentHash == null) {
      throw FormatException(t.invalidLightningInvoice);
    }
    hash = parsed.paymentHash!;
    amount = parsed.amountMsat;
  }
  final evidence = WireLightningEvidence(
    paymentHash: hash,
    preimage: preimage,
    amountMsat: amount,
  );
  if (preimage != null && !evidence.hasMatchingPreimage) {
    throw FormatException(t.preimageMismatch);
  }
  return evidence;
}

OnChainEvidence onChain(String text, {BagatelleLocalizations? l10n}) {
  final t = l10n ?? lookupBagatelleLocalizations(const Locale('fr'));
  final parts = text.trim().toLowerCase().split(':');
  final vout = parts.length == 2 ? int.tryParse(parts[1]) : null;
  if (parts.length > 2 ||
      (parts.length == 2 && (vout == null || vout < 0 || vout > 0xffffffff))) {
    throw FormatException(t.invalidOnchainReference);
  }
  return OnChainEvidence(
    network: BitcoinNetwork.mainnet,
    txid: parts.first,
    vout: vout,
  );
}
