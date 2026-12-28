import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';

import 'fixtures.dart';

// Keep this generator independent of the preview API so it can run unchanged
// against the pre-preview projector at 846b6e6.
Map<String, Object?> projectionCorpus() => {
  for (final policy in AccountingPolicy.values)
    for (var seed = 1; seed <= 3; seed++)
      for (final (name, journal) in _journals(
        policy,
        seed,
      ).entries.map((entry) => (entry.key, entry.value)))
        '${policy.name}/$seed/$name': _snapshot(
          GroupProjector.project(journal),
        ),
};

Map<String, List<SignedLedgerOp>> _journals(AccountingPolicy policy, int seed) {
  final random = Random(seed);
  final root = genesis(policy: policy, secondInviteeReserved: true);
  final amount = BigInt.from(8000 + random.nextInt(100));
  final date = DateTime.fromMillisecondsSinceEpoch(99 * 60000, isUtc: true);
  final spot = rate(finality: RateFinality.provisional, observedAt: date);
  final finalRate = rate(observedAt: date);
  final purchase = sign(
    root,
    expense(
      amount: amount,
      pocket: eur,
      t0: spot,
      labelCommitmentHex: 'ab' * 32,
    ),
  );
  final sats = sign(
    root,
    expense(amount: amount),
    parents: [root],
    minute: 102,
  );
  final refund = sign(
    root,
    expense(amount: BigInt.from(50 + seed), kind: ExpenseKind.refund),
    parents: [sats],
    minute: 103,
  );
  final pocket = policy == AccountingPolicy.satsStandardAtT0 || seed.isEven
      ? Pocket.sats
      : eur;
  final currencyTip = pocket == eur ? purchase : refund;
  final finalize = sign(
    root,
    ExpenseRateFinalized(expenseOpId: purchase.opId, rateSnapshot: finalRate),
    parents: [purchase],
    minute: 104,
  );
  final edit = sign(
    root,
    ExpenseUpdated(
      targetExpenseOpId: purchase.opId,
      replacesOpId: purchase.opId,
      kind: ExpenseKind.expense,
      pocket: eur,
      amount: amount + BigInt.one,
      payerId: alice,
      participants: [ExpenseShareSpec(memberId: bob)],
      occurredAtUtcMinute: 99,
      t0Rate: finalRate,
    ),
    parents: [purchase],
    minute: 105,
  );
  final redact = sign(
    root,
    EvidenceRedacted(
      targetOpId: purchase.opId,
      fieldId: CommitmentFieldId.label,
    ),
    parents: [purchase],
    minute: 106,
  );
  SignedLedgerOp request(int id) => sign(
    root,
    SettlementRequested(
      requestId: opaqueId(id),
      creditorId: alice,
      debtorId: bob,
      pocket: pocket,
      amount: amount,
    ),
    parents: [currencyTip],
    minute: 107,
  );
  final a = request(1);
  final b = request(2);
  final hash = WireLightningEvidence(paymentHash: disclosedPaymentHash);
  final proof = WireLightningEvidence(
    paymentHash: disclosedPaymentHash,
    preimage: '00' * 32,
  );
  final paid = sign(
    root,
    settlement(
      3,
      amount: 2000,
      pocket: pocket,
      requestId: opaqueId(2),
      evidence: hash,
    ),
    author: 4,
    parents: [b],
    minute: 108,
  );
  final duplicate = sign(
    root,
    settlement(
      4,
      amount: 2000,
      pocket: pocket,
      requestId: opaqueId(1),
      evidence: proof,
    ),
    parents: [a],
    minute: 109,
  );
  final contest = sign(
    root,
    SettlementContested(settlementOpId: paid.opId, reasonCode: 'disputed'),
    parents: [paid],
    minute: 110,
  );
  final confirm = sign(
    root,
    SettlementConfirmed(
      settlementOpId: paid.opId,
      acceptedEvidenceOpId: paid.opId,
    ),
    parents: [contest],
    minute: 111,
  );
  final withdraw = sign(
    root,
    SettlementWithdrawn(settlementOpId: paid.opId),
    author: 4,
    parents: [contest],
    minute: 112,
  );
  final reopened = sign(
    root,
    settlement(
      5,
      amount: 2000,
      pocket: pocket,
      requestId: opaqueId(2),
      evidence: proof,
    ),
    author: 4,
    parents: [withdraw],
    minute: 113,
  );
  final voidRequest = sign(
    root,
    OpVoided(targetOpId: a.opId),
    parents: [a],
    minute: 114,
  );
  final voidDeclaration = sign(
    root,
    OpVoided(targetOpId: paid.opId),
    author: 4,
    parents: [paid],
    minute: 115,
  );
  final rename = sign(
    root,
    MemberUpserted(
      member: LedgerMemberSpec(id: alice, authorXOnlyPubkeyHex: pubkey(3)),
      aliasCommitmentHex: 'cd' * 32,
    ),
    parents: [root],
    minute: 116,
  );
  final prefix = [root, purchase, sats, refund, a, b, paid];
  return {
    'provisional-and-missing-parent': [root, purchase, sats, duplicate],
    'competing-fiat-revision-and-redaction': [
      ...prefix,
      finalize,
      edit,
      redact,
    ],
    'concurrent-requests-and-duplicate': [...prefix, duplicate],
    'dispute': [...prefix, contest],
    'resolved-and-concurrent-alias': [...prefix, contest, confirm, duplicate],
    'withdrawn': [...prefix, contest, withdraw],
    'redeclared-after-withdrawal': [
      ...prefix.reversed,
      reopened,
      withdraw,
      contest,
    ],
    'voided-declaration-and-request': [
      ...prefix,
      duplicate,
      voidRequest,
      voidDeclaration,
      rename,
    ],
  };
}

Object _snapshot(GroupProjection p) {
  List<String> ids(Iterable<OpId> ids) =>
      ids.map((id) => id.toHex()).toList()..sort();
  Object? quote(RateSnapshot? rate) => rate == null
      ? null
      : [
          rate.observedAtUtc.toIso8601String(),
          rate.finality.name,
          for (final leg in [rate.btcUsdLeg, rate.forexLeg])
            [
              leg.pair,
              leg.rate.toString(),
              leg.source,
              leg.observedAtUtc.toIso8601String(),
            ],
        ];
  String pocket(Pocket p) => '${p.currency.code}:${p.decimals}';
  Object balances(PocketBalances values) => {
    for (final (key, members) in values.entries.map((e) => (e.key, e.value)))
      pocket(key): {
        for (final entry in members.entries)
          entry.key.value: entry.value.toString(),
      },
  };
  Object? evidence(WirePaymentEvidence? value) => switch (value) {
    null => null,
    WireLightningEvidence() => [
      value.paymentHash,
      value.preimage,
      value.amountMsat?.toString(),
      value.payeePubkeyHex,
      value.hasMatchingPreimage,
      value.verificationStatus.name,
    ],
    CommittedRefEvidence() => [
      value.fieldId.name,
      value.commitmentHex,
      value.network?.name,
      value.vout,
      value.verificationStatus.name,
    ],
  };
  final pockets = {
    ...p.netBalancesByPocket.keys,
    ...p.stayShareByPocket.keys,
    eur,
    Pocket.sats,
  };
  return {
    'genesis': p.genesis?.opId.toHex(),
    'tips': ids(p.appliedTips),
    'clock': [p.maxAppliedClock?.physicalUtcMinute, p.maxAppliedClock?.logical],
    'ordered': p.orderedOps.map((op) => op.opId.toHex()).toList(),
    'missing': ids(p.pendingMissingParentOpIds),
    'members': {
      for (final e in p.members.entries)
        e.key.value: [
          e.value.defaultWeight,
          e.value.authorXOnlyPubkeyHex,
          e.value.claimXOnlyPubkeyHex,
        ],
    },
    'aliases': {
      for (final e in p.aliasSourceOpByMember.entries)
        e.key.value: e.value.toHex(),
    },
    'expenses': [
      for (final e in p.expenses)
        [
          e.rootOpId.toHex(),
          e.effectiveOpId.toHex(),
          e.createdByMemberId.value,
          e.lastEditedByMemberId?.value,
          e.revisionCount,
          quote(e.t0Rate),
        ],
    ],
    'balances': balances(p.netBalancesByPocket),
    'stay': balances(p.stayShareByPocket),
    'provisional': p.provisionalExpenses.map((e) => e.opId.toHex()).toList(),
    'rates': {
      for (final e in p.finalizedExpenseRates.entries)
        e.key.toHex(): quote(e.value),
    },
    'requests': {
      for (final e in p.openSettlementRequests.entries)
        e.key: [e.value.op.opId.toHex(), e.value.remainingAmount.toString()],
    },
    'settlements': {
      for (final e in p.settlements.entries)
        e.key.toHex(): [
          e.value.isPosted,
          e.value.verificationStatus.name,
          e.value.contestReasonCode,
          evidence(e.value.evidence),
        ],
    },
    'contested': ids(p.contestedSettlements.keys),
    'redacted': {
      for (final e in p.redactedFields.entries)
        e.key.toHex(): e.value.map((f) => f.name).toList()..sort(),
    },
    'voided': ids(p.voidedOpIds),
    'explanations': {
      for (final key in pockets)
        pocket(key): {
          for (final member in p.members.keys)
            member.value: [
              for (final line in p.explainMemberBalance(member, key))
                [line.opId.toHex(), line.amount.toString()],
            ],
        },
    },
    'transfers': {
      for (final key in pockets)
        pocket(key): [
          for (final transfer in p.simplifyPocketDebts(key))
            [
              transfer.debtorId.value,
              transfer.creditorId.value,
              transfer.amount.toString(),
            ],
        ],
    },
    'timeTravel': [
      for (final line in p.timeTravelSummary(rate(price: '25000')))
        [
          line.opId.toHex(),
          pocket(line.pocket),
          line.originalAmount.toString(),
          quote(line.t0Rate),
          line.t0Sats?.toString(),
          line.currentSats?.toString(),
          line.savingsSats?.toString(),
        ],
    ],
  };
}

void main() {
  stdout.writeln('{');
  final entries = projectionCorpus().entries.toList();
  for (var i = 0; i < entries.length; i++) {
    final entry = entries[i];
    stdout.writeln(
      '  ${jsonEncode(entry.key)}: ${jsonEncode(entry.value)}${i + 1 == entries.length ? '' : ','}',
    );
  }
  stdout.writeln('}');
}
