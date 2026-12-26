import 'package:bloc/bloc.dart';
import 'package:kit/kit.dart';
import 'package:ledger/ledger.dart';
import 'package:pay/pay.dart';
import 'package:primitives/primitives.dart';

import '../amounts.dart';
import '../workspace.dart';

typedef SettlementDraft = ({
  RateSnapshot? rate,
  bool bitcoin,
  bool busy,
  bool recorded,
  bool overpaymentConfirmed,
  BigInt? suggestedAmount,
  String? status,
  String? warning,
  String? expectedPaymentHashHex,
});

final class SettlementCubit extends Cubit<SettlementDraft> {
  SettlementCubit(this.workspace, this.group)
    : super((
        rate: null,
        bitcoin: false,
        busy: false,
        recorded: false,
        overpaymentConfirmed: false,
        suggestedAmount: null,
        status: null,
        warning: null,
        expectedPaymentHashHex: null,
      ));

  final GroupWorkspace workspace;
  final GroupId group;

  void _update({
    RateSnapshot? rate,
    bool? bitcoin,
    bool? busy,
    bool? recorded,
    bool? overpaymentConfirmed,
    BigInt? suggestedAmount,
    String? status,
    String? warning,
    String? expectedPaymentHashHex,
    bool clearPaymentHash = false,
  }) {
    if (!isClosed) {
      emit((
        rate: rate ?? state.rate,
        bitcoin: bitcoin ?? state.bitcoin,
        busy: busy ?? state.busy,
        recorded: recorded ?? state.recorded,
        overpaymentConfirmed:
            overpaymentConfirmed ?? state.overpaymentConfirmed,
        suggestedAmount: suggestedAmount ?? state.suggestedAmount,
        status: status,
        warning: warning ?? state.warning,
        expectedPaymentHashHex: clearPaymentHash
            ? null
            : expectedPaymentHashHex ?? state.expectedPaymentHashHex,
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

  Future<void> convert(bool enabled, Pocket pocket) async {
    _update(bitcoin: enabled);
    if (!enabled || state.rate != null) return;
    try {
      final rate = await workspace
          .spotQuote(pocket.currency)
          .timeout(const Duration(seconds: 5));
      if (rate?.finality == RateFinality.finalized) {
        _update(rate: rate);
        return;
      }
    } on Object {
      // Offline quotes cannot discharge fiat debt at a finalized rate.
    }
    if (state.bitcoin) _update(status: 'Taux actuel indisponible.');
  }

  void inspectEvidence(KitEvidenceInput? input) {
    if (input == null) {
      _update();
      return;
    }
    if (input.kind != KitEvidenceKind.lightning) {
      _update(clearPaymentHash: true);
      return;
    }
    try {
      final evidence = lightning(input.text, workspace.clock());
      _update(
        // Only a reference entered on this sheet belongs to this settlement.
        expectedPaymentHashHex: evidence.paymentHash,
        status: evidence.hasMatchingPreimage
            ? verificationLabel(VerificationStatus.preimageVerified)
            : 'Hash de paiement : référence non vérifiée.',
      );
    } on FormatException catch (e) {
      _update(
        status: e.message.isEmpty ? 'Preuve Lightning invalide.' : e.message,
      );
    }
  }

  Future<void> request(SuggestedTransfer transfer) async {
    final member = await workspace.currentMember(group);
    if (member != transfer.creditorId) {
      throw StateError('Only the creditor can request');
    }
    final projection = await workspace.project(group);
    if (openRequest(projection, transfer) != null) return;
    await workspace.append(
      group,
      SettlementRequested(
        requestId: encodeLowerHex(randomBytes(16)),
        creditorId: transfer.creditorId,
        debtorId: transfer.debtorId,
        pocket: transfer.pocket,
        amount: transfer.amount,
      ),
    );
  }

  static OpenSettlementRequest? openRequest(
    GroupProjection projection,
    SuggestedTransfer transfer,
  ) => projection.openSettlementRequests.values
      .where(
        (item) =>
            item.request.creditorId == transfer.creditorId &&
            item.request.debtorId == transfer.debtorId &&
            item.request.pocket == transfer.pocket,
      )
      .firstOrNull;

  Future<bool> record(
    SuggestedTransfer transfer,
    BigInt amount,
    KitEvidenceInput? input,
  ) async {
    final useBitcoin = state.bitcoin;
    final quote = state.rate;
    if (state.busy || state.recorded || (useBitcoin && quote == null)) {
      return false;
    }
    final suggested = state.suggestedAmount ?? transfer.amount;
    final confirmed = state.overpaymentConfirmed;
    if (amount > suggested && !confirmed) {
      _update(status: 'Confirme le sur-paiement avant d’enregistrer.');
      return false;
    }
    _update(busy: true);
    final SignedLedgerOp op;
    String? local;
    try {
      final me = await workspace.currentMember(group);
      if (me != transfer.debtorId && me != transfer.creditorId) {
        throw const FormatException(
          'Seules les deux parties peuvent noter ce règlement.',
        );
      }
      final projection = await workspace.project(group);
      final request = openRequest(projection, transfer)?.request;
      final rate = useBitcoin ? quote : null;
      final paidSats = rate?.fiatMinorToSatsExact(
        amount,
        fiatDecimals: transfer.pocket.decimals,
      );
      FieldOpening? opening;
      WirePaymentEvidence? evidence;
      if (input case KitEvidenceInput(
        :final kind,
        :final text,
        :final shareTxid,
      )) {
        switch (kind) {
          case KitEvidenceKind.lightning:
            evidence = lightning(text, workspace.clock());
          case KitEvidenceKind.onChainReference:
            final ref = onChain(text);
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
      op = await workspace.append(
        group,
        SettlementRecorded(
          settlementId: encodeLowerHex(randomBytes(16)),
          payerId: transfer.debtorId,
          payeeId: transfer.creditorId,
          pocket: transfer.pocket,
          amountDischarged: amount,
          paidSats: paidSats,
          settlementRate: rate,
          evidence: evidence,
          requestId: request?.requestId,
        ),
        openings: {?opening?.fieldId: ?opening},
        // Consent covers the displayed excess, not a larger one caused by
        // a remote write while this sheet or its signing work was pending.
        minimumSettlementOwed: confirmed && suggested < amount
            ? suggested
            : amount,
      );
    } on SettlementDebtChanged catch (e) {
      _update(
        busy: false,
        suggestedAmount: e.owed,
        overpaymentConfirmed: false,
        status: 'Le montant dû a changé. Confirme le sur-paiement.',
      );
      return false;
    } on FormatException catch (e) {
      _update(busy: false, status: e.message);
      return false;
    } on Object {
      _update(busy: false, status: 'Impossible d’enregistrer le règlement.');
      return false;
    }
    await _finishRecording(op.opId, local);
    return true;
  }

  Future<void> _finishRecording(OpId opId, String? local) async {
    _update(recorded: true);
    String? warning;
    if (local != null) {
      try {
        await workspace.storePrivateReference(group, opId, local);
      } on Object {
        // The signed transfer is already durable. Retry only the local note.
        try {
          await workspace.storePrivateReference(group, opId, local);
        } on Object {
          warning = 'Règlement enregistré sans la référence privée.';
        }
      }
    }
    _update(busy: false, warning: warning);
  }

  Future<void> confirm(ProjectedSettlement item) async => workspace.append(
    group,
    SettlementConfirmed(
      settlementOpId: item.op.opId,
      acceptedEvidenceOpId:
          item.contestReasonCode != null && item.record.evidence != null
          ? item.op.opId
          : null,
    ),
  );

  Future<void> contest(ProjectedSettlement item) async => workspace.append(
    group,
    SettlementContested(settlementOpId: item.op.opId, reasonCode: 'disputed'),
  );

  Future<void> withdraw(ProjectedSettlement item) async => workspace.append(
    group,
    SettlementWithdrawn(settlementOpId: item.op.opId),
  );
}

WireLightningEvidence lightning(String text, DateTime now) {
  final parts = text.trim().split(RegExp(r'\s+'));
  if (parts.length > 2) {
    throw const FormatException(
      'Saisissez le hash ou BOLT11, puis la preimage.',
    );
  }
  final raw = parts.first.toLowerCase();
  final preimage = parts.length == 2 ? parts.last.toLowerCase() : null;
  final hex = RegExp(r'^[0-9a-f]{64}$');
  if (preimage != null && !hex.hasMatch(preimage)) {
    throw const FormatException(
      'La preimage doit contenir 64 caractères hexadécimaux.',
    );
  }
  var hash = raw;
  BigInt? amount;
  if (!hex.hasMatch(raw)) {
    final parsed = const Bolt11PasteExtractor().extract(raw, now: now);
    if (parsed.paymentHash == null) {
      throw const FormatException('Facture Lightning invalide.');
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
    throw const FormatException('La preimage ne correspond pas à la facture.');
  }
  return evidence;
}

OnChainEvidence onChain(String text) {
  final parts = text.trim().toLowerCase().split(':');
  final vout = parts.length == 2 ? int.tryParse(parts[1]) : null;
  if (parts.length > 2 ||
      (parts.length == 2 && (vout == null || vout < 0 || vout > 0xffffffff))) {
    throw const FormatException('Référence on-chain invalide.');
  }
  return OnChainEvidence(
    network: BitcoinNetwork.mainnet,
    txid: parts.first,
    vout: vout,
  );
}
