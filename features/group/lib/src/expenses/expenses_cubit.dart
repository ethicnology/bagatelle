import 'package:bloc/bloc.dart';
import 'package:ledger/ledger.dart';
import 'package:pay/pay.dart';
import 'package:primitives/primitives.dart';

import '../amounts.dart';
import '../workspace.dart';

typedef ExpenseDraft = ({
  Pocket pocket,
  ExpenseKind kind,
  String digits,
  MemberId payer,
  Map<MemberId, int> weights,
  int time,
  WireLightningEvidence? evidence,
  RateSnapshot? quote,
  bool checkedQuote,
  String? message,
  bool saving,
});

final class ExpensesCubit extends Cubit<ExpenseDraft> {
  ExpensesCubit(
    this.workspace,
    this.group, {
    required this._fiat,
    required Pocket pocket,
    required MemberId payer,
    required Map<MemberId, LedgerMemberSpec> members,
  }) : _members = members,
       super((
         pocket: pocket,
         kind: ExpenseKind.expense,
         digits: '',
         payer: payer,
         weights: Map.unmodifiable(
           members.map((id, spec) => MapEntry(id, spec.defaultWeight)),
         ),
         time: workspace.nowMinute,
         evidence: null,
         quote: null,
         checkedQuote: false,
         message: null,
         saving: false,
       ));

  final GroupWorkspace workspace;
  final GroupId group;
  final Currency _fiat;
  final Map<MemberId, LedgerMemberSpec> _members;

  void _update({
    Pocket? pocket,
    ExpenseKind? kind,
    String? digits,
    MemberId? payer,
    Map<MemberId, int>? weights,
    int? time,
    WireLightningEvidence? evidence,
    bool clearEvidence = false,
    RateSnapshot? quote,
    bool? checkedQuote,
    String? message,
    bool? saving,
  }) {
    if (isClosed) return;
    emit((
      pocket: pocket ?? state.pocket,
      kind: kind ?? state.kind,
      digits: digits ?? state.digits,
      payer: payer ?? state.payer,
      weights: weights == null ? state.weights : Map.unmodifiable(weights),
      time: time ?? state.time,
      evidence: clearEvidence ? null : evidence ?? state.evidence,
      quote: pocket != null && pocket != state.pocket
          ? null
          : quote ?? state.quote,
      checkedQuote:
          checkedQuote ??
          (pocket == null || pocket == state.pocket) && state.checkedQuote,
      message: message,
      saving: saving ?? state.saving,
    ));
  }

  void setDigits(String digits) => _update(digits: digits);
  void setPayer(MemberId payer) => _update(
    payer: payer,
    weights: state.kind == ExpenseKind.advance ? _advanceWeights(payer) : null,
  );
  void setKind(ExpenseKind kind) => _update(
    kind: kind,
    weights: kind == ExpenseKind.advance
        ? _advanceWeights(state.payer)
        : defaults,
  );

  Map<MemberId, int> get defaults =>
      _members.map((id, spec) => MapEntry(id, spec.defaultWeight));

  Map<MemberId, int> _advanceWeights(MemberId payer) {
    final other = _members.keys.where((id) => id != payer).firstOrNull;
    return other == null ? {} : {other: 1};
  }

  void setWeight(MemberId id, int weight) {
    if (state.kind == ExpenseKind.advance) {
      if (id != state.payer && weight > 0) _update(weights: {id: 1});
      return;
    }
    _update(weights: {...state.weights, id: weight});
  }

  void resetWeights() => _update(
    weights: state.kind == ExpenseKind.advance
        ? _advanceWeights(state.payer)
        : defaults,
  );
  void clearWeights() => _update(weights: {});

  final _digitsByPocket = <Pocket, String>{};

  void togglePocket() {
    final pocket = state.pocket == Pocket.sats
        ? Pocket.fiat(_fiat)
        : Pocket.sats;
    final digits = state.digits;
    _digitsByPocket[state.pocket] = digits;
    _update(
      pocket: pocket,
      digits: _digitsByPocket[pocket] ?? digits.split(',').first,
      clearEvidence: true,
      time: workspace.nowMinute,
    );
  }

  Future<void> refreshQuote() async {
    final pocket = state.pocket;
    final time = state.time;
    if (pocket == Pocket.sats || state.checkedQuote) return;
    final quote = await historicalRate(workspace, pocket.currency, time);
    if (!isClosed && pocket == state.pocket && time == state.time) {
      _update(quote: quote, checkedQuote: true);
    }
  }

  KitQuote get equivalent {
    final amount = parseAmount(state.digits, state.pocket);
    final quote = state.quote;
    if (amount == null || quote == null) return (sats: null, finalized: false);
    try {
      return (
        sats: quote.fiatMinorToSatsExact(
          amount,
          fiatDecimals: state.pocket.decimals,
        ),
        finalized: quote.finality == RateFinality.finalized,
      );
    } on ArgumentError {
      return (sats: null, finalized: false);
    }
  }

  Future<String?> pasteInvoice(String text) async {
    final journal = await workspace.ledger.readOps(group);
    final hashes = {
      for (final row in journal)
        if (row.op.payload case ExpenseAdded(
          evidence: WireLightningEvidence(:final paymentHash),
        ))
          paymentHash,
    };
    final parsed = const Bolt11PasteExtractor().extract(
      text,
      now: workspace.clock(),
      existingPaymentHashes: hashes,
    );
    final status = invoiceMessage(parsed.status);
    if (parsed.status == Bolt11PasteStatus.valid ||
        parsed.status == Bolt11PasteStatus.expiredPastReceipt) {
      _update(
        pocket: Pocket.sats,
        digits: parsed.suggestedSats!.toString(),
        time: CoarseHlc.utcMinute(parsed.timestampUtc!),
        evidence: WireLightningEvidence(
          paymentHash: parsed.paymentHash!,
          amountMsat: parsed.amountMsat,
        ),
        message: status,
      );
      return parsed.sanitizedMemo;
    }
    _update(message: status);
    return null;
  }

  bool get canSave =>
      !state.saving &&
      parseAmount(state.digits, state.pocket) != null &&
      state.weights.values.any((value) => value > 0);

  Future<SignedLedgerOp?> save(String label) async {
    if (!canSave) return null;
    final draft = state;
    _update(saving: true);
    try {
      final sanitized = sanitizeNote(label);
      final opening = sanitized.trim().isEmpty
          ? null
          : FieldOpening.fresh(
              fieldId: CommitmentFieldId.label,
              value: sanitized,
            );
      final rate = draft.pocket == Pocket.sats
          ? null
          : draft.checkedQuote
          ? draft.quote
          : await historicalRate(workspace, draft.pocket.currency, draft.time);
      final result = await workspace.append(
        group,
        ExpenseAdded(
          kind: draft.kind,
          pocket: draft.pocket,
          amount: parseAmount(draft.digits, draft.pocket)!,
          payerId: draft.payer,
          participants: [
            for (final item in draft.weights.entries)
              if (item.value > 0)
                ExpenseShareSpec(memberId: item.key, weight: item.value),
          ],
          occurredAtUtcMinute: draft.time,
          t0Rate: rate,
          labelCommitmentHex: opening == null
              ? null
              : await CommitmentManager.computeCommitmentHex(opening),
          evidence: draft.evidence,
        ),
        openings: {CommitmentFieldId.label: ?opening},
      );
      _update(saving: false);
      return result;
    } on Object {
      _update(saving: false, message: 'Impossible d’enregistrer la dépense.');
      return null;
    }
  }

  Future<void> voidExpense(OpId id) async =>
      workspace.append(group, OpVoided(targetOpId: id));

  Future<void> redact(OpId id, CommitmentFieldId field) async =>
      workspace.append(group, EvidenceRedacted(targetOpId: id, fieldId: field));
}

typedef KitQuote = ({BigInt? sats, bool finalized});

Future<RateSnapshot?> historicalRate(
  GroupWorkspace workspace,
  Currency fiat,
  int time,
) async {
  try {
    return await workspace
        .historicalQuote(fiat, time)
        .timeout(const Duration(seconds: 3));
  } on Object {
    return null;
  }
}

String? invoiceMessage(Bolt11PasteStatus status) => switch (status) {
  Bolt11PasteStatus.valid => null,
  Bolt11PasteStatus.expiredPastReceipt =>
    'Facture expirée : reçu historique uniquement.',
  Bolt11PasteStatus.amountless =>
    'Facture sans montant : saisissez un montant.',
  Bolt11PasteStatus.badChecksum => 'Somme de contrôle BOLT11 invalide.',
  Bolt11PasteStatus.badSignature => 'Signature BOLT11 invalide.',
  Bolt11PasteStatus.malformed => 'Facture BOLT11 invalide.',
  Bolt11PasteStatus.testNetworkRejected =>
    'Facture de test refusée sur le réseau principal.',
  Bolt11PasteStatus.duplicateHash =>
    'Cette facture figure déjà dans les dépenses.',
};
