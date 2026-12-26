import 'dart:typed_data';

import 'package:decimal/decimal.dart';
import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';

final alice = MemberId('m0');
final bob = MemberId('m1');
final carol = MemberId('m2');
final eur = Pocket.fiat(Currency.eur);
final usd = Pocket.fiat(Currency.usd);
final jpy = Pocket.fiat(Currency.jpy);
const disclosedPaymentHash =
    '66687aadf862bd776c8fc18b8e9f8e20089714856ee233b3902a591d0d5f2925';

// Public, fixed test scalars; never use these fixtures for live signing.
Uint8List fixtureScalar(int value) => Uint8List(32)..[31] = value;
String pubkey(int value) => encodeLowerHex(
  const Secp256k1Adapter().deriveXOnlyPubkey(fixtureScalar(value)),
);

SignedLedgerOp genesis({
  AccountingPolicy policy = AccountingPolicy.twoPocketFiatPreserved,
  bool bound = true,
  bool? inviteeBound,
  bool inviteeReserved = false,
  bool secondInviteeReserved = false,
}) {
  final hlc = CoarseHlc(100, 0);
  return LedgerOpCodec.sign(
    hlc: hlc,
    payload: GroupCreated(
      genesisNonce16: '000102030405060708090a0b0c0d0e0f',
      accountingPolicy: policy,
      defaultFiatCurrency: Currency.eur,
      members: [
        LedgerMemberSpec(
          id: bob,
          defaultWeight: 2,
          authorXOnlyPubkeyHex: !inviteeReserved && (inviteeBound ?? bound)
              ? pubkey(4)
              : null,
          claimXOnlyPubkeyHex: inviteeReserved ? pubkey(4) : null,
        ),
        LedgerMemberSpec(
          id: alice,
          authorXOnlyPubkeyHex: bound ? pubkey(3) : null,
        ),
        if (secondInviteeReserved)
          LedgerMemberSpec(id: carol, claimXOnlyPubkeyHex: pubkey(8)),
      ],
      hlc: hlc,
    ),
    secretKey32: fixtureScalar(3),
    auxRand32: Uint8List(32),
  );
}

SignedLedgerOp sign(
  SignedLedgerOp root,
  LedgerOpPayload payload, {
  int minute = 101,
  int author = 3,
  List<SignedLedgerOp>? parents,
}) => LedgerOpCodec.sign(
  groupId: root.groupId,
  hlc: CoarseHlc(minute, 0),
  causalParents: (parents ?? [root]).map((op) => op.opId),
  payload: payload,
  secretKey32: fixtureScalar(author),
  auxRand32: Uint8List(32),
);

ExpenseAdded expense({
  required BigInt amount,
  Pocket pocket = Pocket.sats,
  RateSnapshot? t0,
  ExpenseKind kind = ExpenseKind.expense,
  String? labelCommitmentHex,
  WirePaymentEvidence? evidence,
  MemberId? payer,
  List<ExpenseShareSpec>? participants,
  int occurredAtUtcMinute = 99,
}) => ExpenseAdded(
  kind: kind,
  pocket: pocket,
  amount: amount,
  payerId: payer ?? alice,
  participants: participants ?? [ExpenseShareSpec(memberId: bob)],
  occurredAtUtcMinute: occurredAtUtcMinute,
  t0Rate: t0,
  labelCommitmentHex: labelCommitmentHex,
  evidence: evidence,
);

RateSnapshot rate({
  String price = '10000',
  String code = 'EUR',
  String source = 'bull',
  RateFinality finality = RateFinality.finalized,
  DateTime? observedAt,
}) {
  final now = observedAt ?? DateTime.utc(2026, 1, 2, 3, 4, 59);
  return RateSnapshot(
    btcUsdLeg: RateLeg(
      pair: 'BTC/USD',
      rate: Decimal.parse(price),
      source: source,
      observedAtUtc: now,
    ),
    forexLeg: RateLeg(
      pair: 'USD/$code',
      rate: Decimal.parse('1'),
      source: 'ecb',
      observedAtUtc: now,
    ),
    observedAtUtc: now,
    finality: finality,
  );
}

SettlementRecorded settlement(
  int id, {
  int amount = 10,
  Pocket pocket = Pocket.sats,
  String? requestId,
  WirePaymentEvidence? evidence,
  bool reverse = false,
}) => SettlementRecorded(
  settlementId: opaqueId(id),
  payerId: reverse ? alice : bob,
  payeeId: reverse ? bob : alice,
  pocket: pocket,
  amountDischarged: BigInt.from(amount),
  requestId: requestId,
  evidence: evidence,
);

String opaqueId(int id) => id.toRadixString(16).padLeft(32, '0');

void same(Object? actual, Object? expected) {
  if (actual != expected) throw StateError('Expected $expected, got $actual');
}

void invalid(void Function() run) {
  try {
    run();
  } on FormatException {
    return;
  }
  throw StateError('Expected FormatException');
}

BigInt balance(GroupProjection projection, MemberId member, Pocket pocket) =>
    projection.netBalancesByPocket[pocket]?[member] ?? BigInt.zero;
