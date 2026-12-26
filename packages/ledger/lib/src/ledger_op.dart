import 'dart:convert';
import 'dart:typed_data';

import 'package:decimal/decimal.dart';
import 'package:pay/pay.dart';
import 'package:primitives/primitives.dart';

part 'ledger_op_codec.dart';
part 'lisbon_demo_data.dart';

/// Build-time signed, synthetic data for the isolated Lisbon prototype.
/// This entry point takes no input and cannot decode external operations.
abstract final class LisbonDemoFixture {
  static final groupId = GroupId.fromHex(_lisbonDemoRows.first.$1);

  static List<SignedLedgerOp> load() => [
    for (final (id, core, sig, _) in _lisbonDemoRows)
      LedgerOpCodec._decode(
        base64Decode(core),
        declaredOpId: OpId.fromHex(id),
        signatureHex: sig,
        // The fixture test verifies every embedded signature via decode().
        verifySignature: false,
      ),
  ];

  static String? expenseLabel(int row) => _lisbonDemoRows[row].$4;
}

sealed class WirePaymentEvidence {
  const WirePaymentEvidence();

  VerificationStatus get verificationStatus;
}

/// Only fields needed to identify or validate a disclosed Lightning receipt.
final class WireLightningEvidence extends WirePaymentEvidence {
  WireLightningEvidence({
    required String paymentHash,
    String? preimage,
    BigInt? amountMsat,
    String? payeePubkeyHex,
  }) : _evidence = LightningEvidence(
         paymentHash: paymentHash,
         preimage: preimage,
         amountMsat: amountMsat == null ? null : Int64Wire.check(amountMsat),
         payeePubkeyHex: payeePubkeyHex,
       );

  factory WireLightningEvidence.fromPaymentEvidence(
    LightningEvidence evidence,
  ) {
    return WireLightningEvidence(
      paymentHash: evidence.paymentHash,
      preimage: evidence.preimage,
      amountMsat: evidence.amountMsat,
      payeePubkeyHex: evidence.payeePubkeyHex,
    );
  }

  final LightningEvidence _evidence;
  String get paymentHash => _evidence.paymentHash;
  String? get preimage => _evidence.preimage;
  BigInt? get amountMsat => _evidence.amountMsat;
  String? get payeePubkeyHex => _evidence.payeePubkeyHex;
  bool get hasMatchingPreimage => _evidence.hasMatchingPreimage;

  @override
  VerificationStatus get verificationStatus => _evidence.verificationStatus;
}

final class CommittedRefEvidence extends WirePaymentEvidence {
  CommittedRefEvidence({
    required this.fieldId,
    required this.commitmentHex,
    this.network,
    this.vout,
  }) {
    decodeLowerHex(commitmentHex, length: 32);
    if (vout case final value? when value < 0 || value > 0xffffffff) {
      throw ArgumentError('Invalid output index');
    }
    if (fieldId == CommitmentFieldId.onChainRef && network != null) return;
    if (fieldId == CommitmentFieldId.externalRef &&
        network == null &&
        vout == null) {
      return;
    }
    throw ArgumentError('Invalid committed reference fields');
  }

  final CommitmentFieldId fieldId;
  final BitcoinNetwork? network;
  final int? vout;
  final String commitmentHex;

  @override
  VerificationStatus get verificationStatus => VerificationStatus.unverifiedRef;
}

final class LedgerMemberSpec {
  LedgerMemberSpec({
    required this.id,
    this.defaultWeight = 1,
    this.authorXOnlyPubkeyHex,
    this.claimXOnlyPubkeyHex,
  }) {
    _weight(defaultWeight);
    if (authorXOnlyPubkeyHex case final key?) decodeLowerHex(key, length: 32);
    if (claimXOnlyPubkeyHex case final key?) {
      if (authorXOnlyPubkeyHex != null) {
        throw const FormatException('A bound member cannot retain a claim key');
      }
      decodeLowerHex(key, length: 32);
    }
  }

  final MemberId id;
  final int defaultWeight;
  final String? authorXOnlyPubkeyHex;
  final String? claimXOnlyPubkeyHex;
}

final class ExpenseShareSpec {
  ExpenseShareSpec({
    required this.memberId,
    this.weight = 1,
    this.exactShareOverride,
  }) {
    _weight(weight);
    if (exactShareOverride case final amount?) {
      if (Int64Wire.check(amount).isNegative) {
        throw ArgumentError('An exact share cannot be negative');
      }
    }
  }

  final MemberId memberId;
  final int weight;
  final BigInt? exactShareOverride;
}

sealed class LedgerOpPayload {
  const LedgerOpPayload();
}

/// Domain union for the immutable canonical payload.
typedef LedgerOp = LedgerOpPayload;

final class GroupCreated extends LedgerOpPayload {
  GroupCreated({
    required this.genesisNonce16,
    required this.accountingPolicy,
    required this.defaultFiatCurrency,
    required Iterable<LedgerMemberSpec> members,
    required this.hlc,
  }) : members = List.unmodifiable(
         members.toList()..sort((a, b) => a.id.compareTo(b.id)),
       ) {
    decodeLowerHex(genesisNonce16, length: 16);
    if (defaultFiatCurrency == Currency.sats) {
      throw ArgumentError('Expected a default fiat currency');
    }
    _uniqueNonempty(this.members.map((member) => member.id));
    final keys = <String>{};
    for (final member in this.members) {
      if ((member.authorXOnlyPubkeyHex ?? member.claimXOnlyPubkeyHex)
          case final key? when !keys.add(key)) {
        throw const FormatException('Duplicate member signing key');
      }
    }
  }

  final String genesisNonce16;
  final AccountingPolicy accountingPolicy;
  final Currency defaultFiatCurrency;
  final List<LedgerMemberSpec> members;
  final CoarseHlc hlc;
}

final class MemberUpserted extends LedgerOpPayload {
  MemberUpserted({required this.member, this.aliasCommitmentHex}) {
    if (aliasCommitmentHex case final alias?) decodeLowerHex(alias, length: 32);
  }

  final LedgerMemberSpec member;
  final String? aliasCommitmentHex;
}

enum ExpenseCategory {
  general,
  food,
  lodging,
  transport,
  groceries,
  activity,
  shopping,
  entertainment,
}

sealed class ExpenseRevision extends LedgerOpPayload {
  ExpenseRevision({
    required this.kind,
    required this.pocket,
    required this.amount,
    required this.payerId,
    required Iterable<ExpenseShareSpec> participants,
    required this.occurredAtUtcMinute,
    this.category = ExpenseCategory.general,
    this.t0Rate,
    this.labelCommitmentHex,
    this.evidence,
  }) : participants = List.unmodifiable(
         participants.toList()
           ..sort((a, b) => a.memberId.compareTo(b.memberId)),
       ) {
    _positive(amount);
    _uniqueNonempty(this.participants.map((share) => share.memberId));
    CoarseHlc(occurredAtUtcMinute, 0);
    if (kind == ExpenseKind.advance &&
        (this.participants.length != 1 ||
            this.participants.single.memberId == payerId)) {
      throw ArgumentError('An advance must name one other member');
    }
    var overridden = BigInt.zero;
    var flexible = false;
    for (final share in this.participants) {
      final exact = share.exactShareOverride;
      if (exact == null) {
        flexible = true;
      } else {
        overridden += exact;
      }
    }
    if (overridden > amount || (!flexible && overridden != amount)) {
      throw ArgumentError('Exact shares do not fit the expense total');
    }
    if (labelCommitmentHex case final label?) decodeLowerHex(label, length: 32);
    _checkRate(pocket, t0Rate);
  }

  final ExpenseKind kind;
  final Pocket pocket;
  final BigInt amount;
  final MemberId payerId;
  final List<ExpenseShareSpec> participants;
  final int occurredAtUtcMinute;
  final ExpenseCategory category;
  final RateSnapshot? t0Rate;
  final String? labelCommitmentHex;
  final WirePaymentEvidence? evidence;
}

final class ExpenseAdded extends ExpenseRevision {
  ExpenseAdded({
    required super.kind,
    required super.pocket,
    required super.amount,
    required super.payerId,
    required super.participants,
    required super.occurredAtUtcMinute,
    super.category,
    super.t0Rate,
    super.labelCommitmentHex,
    super.evidence,
  });
}

final class ExpenseUpdated extends ExpenseRevision {
  ExpenseUpdated({
    required this.targetExpenseOpId,
    required this.replacesOpId,
    required super.kind,
    required super.pocket,
    required super.amount,
    required super.payerId,
    required super.participants,
    required super.occurredAtUtcMinute,
    super.category,
    super.t0Rate,
    super.labelCommitmentHex,
    super.evidence,
  });

  final OpId targetExpenseOpId;
  final OpId replacesOpId;
}

final class ExpenseRateFinalized extends LedgerOpPayload {
  ExpenseRateFinalized({
    required this.expenseOpId,
    required this.rateSnapshot,
  }) {
    if (rateSnapshot.finality != RateFinality.finalized) {
      throw ArgumentError('Rate finalization requires a finalized snapshot');
    }
  }

  final OpId expenseOpId;
  final RateSnapshot rateSnapshot;
}

final class SettlementRequested extends LedgerOpPayload {
  SettlementRequested({
    required this.requestId,
    required this.creditorId,
    required this.debtorId,
    required this.pocket,
    required this.amount,
  }) {
    _opaqueId(requestId);
    _differentMembers(creditorId, debtorId);
    _positive(amount);
  }
  final String requestId;
  final MemberId creditorId;
  final MemberId debtorId;
  final Pocket pocket;
  final BigInt amount;
}

final class SettlementRecorded extends LedgerOpPayload {
  SettlementRecorded({
    required this.settlementId,
    required this.payerId,
    required this.payeeId,
    required this.pocket,
    required this.amountDischarged,
    this.paidSats,
    this.settlementRate,
    this.requestId,
    this.evidence,
  }) {
    _opaqueId(settlementId);
    if (requestId case final id?) _opaqueId(id);
    _differentMembers(payerId, payeeId);
    _positive(amountDischarged);
    if (paidSats case final amount?) _positive(amount);
    _checkRate(pocket, settlementRate);
    if (settlementRate != null && paidSats == null ||
        pocket != Pocket.sats &&
            paidSats != null &&
            settlementRate?.finality != RateFinality.finalized ||
        pocket == Pocket.sats &&
            paidSats != null &&
            paidSats != amountDischarged) {
      throw ArgumentError('Invalid Bitcoin settlement amount or rate');
    }
  }

  final String settlementId;
  final MemberId payerId;
  final MemberId payeeId;
  final Pocket pocket;
  final BigInt amountDischarged;
  final BigInt? paidSats;
  final RateSnapshot? settlementRate;
  final String? requestId;
  final WirePaymentEvidence? evidence;
}

final class SettlementConfirmed extends LedgerOpPayload {
  const SettlementConfirmed({
    required this.settlementOpId,
    this.acceptedEvidenceOpId,
  });

  final OpId settlementOpId;

  /// Required to resolve a contest; references an evidence-bearing core in
  /// the same settlement equivalence class, never its detachable opening.
  final OpId? acceptedEvidenceOpId;
}

final class SettlementContested extends LedgerOpPayload {
  SettlementContested({
    required this.settlementOpId,
    required this.reasonCode,
  }) {
    if (!_isToken(reasonCode)) {
      throw const FormatException('Invalid reason code');
    }
  }

  final OpId settlementOpId;
  final String reasonCode;
}

final class SettlementWithdrawn extends LedgerOpPayload {
  const SettlementWithdrawn({required this.settlementOpId});
  final OpId settlementOpId;
}

final class OpVoided extends LedgerOpPayload {
  const OpVoided({required this.targetOpId});
  final OpId targetOpId;
}

final class EvidenceRedacted extends LedgerOpPayload {
  const EvidenceRedacted({required this.targetOpId, required this.fieldId});
  final OpId targetOpId;
  final CommitmentFieldId fieldId;
}

/// Immutable, cryptographically verified core. Construct through the codec.
final class SignedLedgerOp {
  SignedLedgerOp._({
    required this.groupId,
    required this.opId,
    required Iterable<OpId> causalParents,
    required this.hlc,
    required this.authorXOnlyPubkeyHex,
    required this.payload,
    required this.signatureHex,
    required Uint8List unsignedCoreBytes,
  }) : causalParents = List.unmodifiable(causalParents),
       unsignedCoreBytes = Uint8List.fromList(unsignedCoreBytes)
           .asUnmodifiableView();

  final GroupId groupId;
  final OpId opId;
  final List<OpId> causalParents;
  final CoarseHlc hlc;
  final String authorXOnlyPubkeyHex;
  final LedgerOpPayload payload;
  final String signatureHex;
  final Uint8List unsignedCoreBytes;

  Map<CommitmentFieldId, String> get commitments {
    final (label, evidence) = switch (payload) {
      ExpenseRevision(:final labelCommitmentHex, :final evidence) => (
        labelCommitmentHex,
        evidence,
      ),
      SettlementRecorded(:final evidence) => (null, evidence),
      _ => (null, null),
    };
    return Map.unmodifiable({
      CommitmentFieldId.label: ?label,
      if (payload case MemberUpserted(aliasCommitmentHex: final alias?))
        CommitmentFieldId.memberAlias: alias,
      if (evidence is CommittedRefEvidence)
        evidence.fieldId: evidence.commitmentHex,
    });
  }
}

void _uniqueNonempty(Iterable<MemberId> ids) {
  final unique = ids.toSet();
  if (unique.isEmpty || unique.length != ids.length) {
    throw ArgumentError('Expected unique nonempty member IDs');
  }
}

void _weight(int value) {
  if (value < 1 || value > 9007199254740991) {
    throw ArgumentError('Expected positive, JavaScript-safe weight');
  }
}

void _positive(BigInt value) {
  if (Int64Wire.check(value) <= BigInt.zero) {
    throw ArgumentError('Expected a positive amount');
  }
}

void _opaqueId(String value) {
  decodeLowerHex(value, length: value.length == 32 ? 16 : 32);
}

void _differentMembers(MemberId a, MemberId b) {
  if (a == b) throw ArgumentError('Expected distinct counterparties');
}

String _fiatCode(RateSnapshot rate) => rate.forexLeg.pair.substring(4);

void _checkRate(Pocket pocket, RateSnapshot? rate) {
  if (rate != null &&
      (pocket == Pocket.sats || _fiatCode(rate) != pocket.currency.code)) {
    throw ArgumentError('Rate currency must match the fiat pocket');
  }
}

final _token = RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9_.:-]{0,47}$');
bool _isToken(String value) => _token.firstMatch(value)?.end == value.length;
