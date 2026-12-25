import 'dart:typed_data';

import 'package:decimal/decimal.dart';
import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';

import 'workspace.dart';

RateSnapshot demoRate(Currency currency, DateTime time, {required bool spot}) =>
    RateSnapshot(
      btcUsdLeg: RateLeg(
        pair: 'BTC/USD',
        rate: Decimal.fromInt(spot ? 97850 : 70250),
        source: 'demo',
        observedAtUtc: time,
      ),
      forexLeg: RateLeg(
        pair: 'USD/${currency.code}',
        rate: Decimal.parse(currency == Currency.eur ? '0.93' : '1'),
        source: 'demo',
        observedAtUtc: time,
      ),
      observedAtUtc: time,
      finality: RateFinality.finalized,
    );

Future<GroupId> seedLisbon(
  GroupWorkspace workspace, {
  Future<void> Function()? yieldToUi,
}) async {
  final group = await workspace.create(
    title: 'Séjour Lisbonne',
    members: const [
      (name: 'Camille', weight: 1),
      (name: 'Jules', weight: 2),
      (name: 'Nadia', weight: 1),
      (name: 'Theo', weight: 1),
    ],
    currency: Currency.eur,
    policy: AccountingPolicy.twoPocketFiatPreserved,
    bindAllMembers: true,
    yieldToUi: yieldToUi,
  );
  final camille = MemberId('m0');
  final jules = MemberId('m1');
  final nadia = MemberId('m2');
  final theo = MemberId('m3');
  final fiat = Pocket.fiat(Currency.eur);
  final now = workspace.nowMinute;
  final rate = demoRate(
    Currency.eur,
    DateTime.fromMillisecondsSinceEpoch((now - 1440) * 60000, isUtc: true),
    spot: false,
  );
  for (final (label, payer, pocket, amount, minutes) in [
    ('Appartement · Alfama', camille, fiat, 28750, 1440),
    ('Dîner à la terrasse', jules, fiat, 8600, 180),
    ('Tram 28', nadia, Pocket.sats, 17500, 40),
    ('Pastéis de Belém', camille, fiat, 2400, 20),
  ]) {
    if (yieldToUi != null) await yieldToUi();
    final opening = FieldOpening.fresh(
      fieldId: CommitmentFieldId.label,
      value: label,
    );
    await workspace.append(
      group,
      ExpenseAdded(
        kind: ExpenseKind.expense,
        pocket: pocket,
        amount: BigInt.from(amount),
        payerId: payer,
        participants: [
          for (final member in [camille, jules, nadia, theo])
            ExpenseShareSpec(memberId: member, weight: member == jules ? 2 : 1),
        ],
        occurredAtUtcMinute: now - minutes,
        t0Rate: pocket == Pocket.sats ? null : rate,
        labelCommitmentHex: await CommitmentManager.computeCommitmentHex(
          opening,
        ),
      ),
      openings: {opening.fieldId: opening},
    );
  }
  if (yieldToUi != null) await yieldToUi();
  await workspace.append(
    group,
    SettlementRequested(
      requestId: encodeLowerHex(randomBytes(16)),
      debtorId: jules,
      creditorId: camille,
      pocket: fiat,
      amount: BigInt.from(2000),
    ),
  );
  final preimage = Uint8List.fromList(List.filled(32, 23));
  if (yieldToUi != null) await yieldToUi();
  await workspace.append(
    group,
    SettlementRecorded(
      settlementId: encodeLowerHex(randomBytes(16)),
      payerId: camille,
      payeeId: nadia,
      pocket: Pocket.sats,
      amountDischarged: BigInt.from(1200),
      evidence: WireLightningEvidence(
        paymentHash: Bytes32.sha256(preimage).toHex(),
        preimage: encodeLowerHex(preimage),
      ),
    ),
  );
  return group;
}
