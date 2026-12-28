import 'dart:convert';
import 'dart:io';

import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:test/test.dart';

import 'fixtures.dart';
import 'repayment_projection_corpus.dart';

void main() {
  test('a noncanonical receipt on a same-ID declaration is not inherited', () {
    final root = genesis();
    final bill = sign(root, expense(amount: BigInt.from(100)));
    final canonical = sign(
      root,
      settlement(27, amount: 30),
      author: 4,
      minute: 102,
      parents: [bill],
    );
    final alias = sign(
      root,
      settlement(
        27,
        amount: 30,
        evidence: CommittedRefEvidence(
          fieldId: CommitmentFieldId.externalRef,
          commitmentHex: 'ab' * 32,
        ),
      ),
      author: 4,
      minute: 103,
      parents: [bill],
    );
    expect(canonical.opId.compareTo(alias.opId), lessThan(0));
    final projection = GroupProjector.project([root, bill, canonical, alias]);
    final item = projection.settlements.values.single;
    expect(item.op.opId, canonical.opId);
    expect(item.evidence, isNull);
    expect(item.evidenceSourceOpId, isNull);
    expect(item.isPosted, isTrue);
  });

  test('public projections match the 846b6e6 corpus', () async {
    final file = File('test/fixtures/repayment_projection_846b6e6.json');
    final fixture =
        await (await file.exists()
                ? file
                : File('packages/ledger/${file.path}'))
            .readAsString();
    expect(projectionCorpus(), jsonDecode(fixture));
  });

  for (final policy in AccountingPolicy.values) {
    for (final pocket in [eur, Pocket.sats]) {
      if (policy == AccountingPolicy.satsStandardAtT0 && pocket == eur) {
        continue;
      }
      for (final initial in [
        'none',
        'withdrawn',
        'posted',
        'unlinked',
        'contested',
      ]) {
        test(
          '$policy $pocket: $initial preview matches signed balances, transfers and requests',
          () {
            final root = genesis(policy: policy);
            final bill = sign(
              root,
              expense(amount: BigInt.from(10000), pocket: pocket),
            );
            SignedLedgerOp request(int id) => sign(
              root,
              SettlementRequested(
                requestId: opaqueId(id),
                creditorId: alice,
                debtorId: bob,
                pocket: pocket,
                amount: BigInt.from(2000),
              ),
              parents: [bill],
            );
            final lower = request(1);
            final higher = request(2);
            final evidence = WireLightningEvidence(
              paymentHash: disclosedPaymentHash,
            );
            final prior = sign(
              root,
              settlement(
                3,
                amount: 2000,
                pocket: pocket,
                evidence: evidence,
                requestId: initial == 'unlinked' ? null : opaqueId(2),
              ),
              author: 4,
              parents: [higher],
              minute: 102,
            );
            final removed = sign(
              root,
              SettlementWithdrawn(settlementOpId: prior.opId),
              author: 4,
              parents: [prior],
              minute: 103,
            );
            final contested = sign(
              root,
              SettlementContested(
                settlementOpId: prior.opId,
                reasonCode: 'disputed',
              ),
              parents: [prior],
              minute: 103,
            );
            final journal = [
              root,
              bill,
              lower,
              higher,
              if (initial != 'none') prior,
              if (initial == 'withdrawn') removed,
              if (initial == 'contested') contested,
            ];
            final before = GroupProjector.project(journal);
            final record = settlement(
              4,
              amount: 2000,
              pocket: pocket,
              requestId: opaqueId(1),
              evidence: evidence,
            );
            final result = before.previewRepayment(
              record,
              authorPublicKey: pubkey(4),
              causalParents: before.appliedTips,
            );
            if (initial == 'contested') {
              expect(result, RepaymentUnavailable.disputed);
            } else {
              expect(result, isA<RepaymentPreview>());
            }
            final preview = result is RepaymentPreview ? result : null;
            final after = GroupProjector.project([
              ...journal,
              sign(
                root,
                record,
                author: 4,
                parents: journal
                    .where((op) => before.appliedTips.contains(op.opId))
                    .toList(),
                minute: 104,
              ),
            ]);
            expect(
              preview?.balances ?? before.netBalancesByPocket[pocket],
              after.netBalancesByPocket[pocket],
              reason: 'balance delta',
            );
            expect(
              _transfers(
                preview?.transfers ?? before.simplifyPocketDebts(pocket),
              ),
              _transfers(after.simplifyPocketDebts(pocket)),
              reason: 'simplified transfers',
            );
            expect(
              _requests(preview?.requests ?? before.openSettlementRequests),
              _requests(after.openSettlementRequests),
              reason: 'remaining requests',
            );
          },
        );
      }
    }
  }

  test('a fiat proposal cannot be previewed in the sats-standard policy', () {
    final root = genesis(policy: AccountingPolicy.satsStandardAtT0);
    final record = settlement(1, pocket: eur);
    final before = GroupProjector.project([root]);
    final after = GroupProjector.project([root, sign(root, record)]);
    expect(after.settlements, isEmpty);
    expect(
      before.previewRepayment(
        record,
        authorPublicKey: pubkey(3),
        causalParents: before.appliedTips,
      ),
      RepaymentUnavailable.inadmissible,
    );
  });

  test('a proposal cannot be previewed when a party is not a member', () {
    final root = genesis();
    final record = SettlementRecorded(
      settlementId: opaqueId(1),
      payerId: carol,
      payeeId: alice,
      pocket: Pocket.sats,
      amountDischarged: BigInt.from(10),
    );
    final before = GroupProjector.project([root]);
    final after = GroupProjector.project([root, sign(root, record)]);
    expect(after.settlements, isEmpty);
    expect(
      before.previewRepayment(
        record,
        authorPublicKey: pubkey(3),
        causalParents: before.appliedTips,
      ),
      RepaymentUnavailable.inadmissible,
    );
  });

  test('only a bound party can preview a declaration', () {
    final root = genesis(secondInviteeReserved: true);
    final projection = GroupProjector.project([root]);
    final record = settlement(1);
    for (final author in [8, 9]) {
      expect(
        GroupProjector.project([root, sign(root, record, author: author)])
            .settlements,
        isEmpty,
      );
      expect(
        projection.previewRepayment(
          record,
          authorPublicKey: pubkey(author),
          causalParents: projection.appliedTips,
        ),
        RepaymentUnavailable.inadmissible,
      );
    }
  });

  test('a linked declaration must be signed on the current frontier', () {
    final root = genesis();
    final request = sign(
      root,
      SettlementRequested(
        requestId: opaqueId(1),
        creditorId: alice,
        debtorId: bob,
        pocket: Pocket.sats,
        amount: BigInt.from(10),
      ),
    );
    final before = GroupProjector.project([root, request]);
    final record = settlement(1, requestId: opaqueId(1));
    final concurrent = GroupProjector.project([
      root,
      request,
      sign(root, record, author: 4),
    ]);
    expect(concurrent.openSettlementRequests, contains(opaqueId(1)));
    expect(
      before.previewRepayment(
        record,
        authorPublicKey: pubkey(4),
        causalParents: {root.opId},
      ),
      RepaymentUnavailable.inadmissible,
    );
    final result = before.previewRepayment(
      record,
      authorPublicKey: pubkey(4),
      causalParents: before.appliedTips,
    );
    expect((result as RepaymentPreview).requests, isEmpty);
    expect(
      GroupProjector.project([
        root,
        request,
        sign(root, record, author: 4, parents: [request]),
      ]).openSettlementRequests,
      isEmpty,
    );
  });

  test('an equivalent declaration with no change is already posted', () {
    final root = genesis();
    final evidence = WireLightningEvidence(paymentHash: disclosedPaymentHash);
    final paid = sign(root, settlement(1, evidence: evidence));
    final before = GroupProjector.project([root, paid]);
    expect(
      before.previewRepayment(
        settlement(2, evidence: evidence),
        authorPublicKey: pubkey(4),
        causalParents: before.appliedTips,
      ),
      RepaymentUnavailable.alreadyPosted,
    );
  });

  for (final variant in [
    'unlinked',
    'unknown',
    'wrong direction',
    'wrong pocket',
    'exactly consumed',
    'overpaid',
    'sats discharge fiat',
  ]) {
    test('preview matches posting with request linkage: $variant', () {
      final root = genesis();
      final bill = sign(root, expense(amount: BigInt.from(10000), pocket: eur));
      final request = _request(
        root,
        bill,
        1,
        reversed: variant == 'wrong direction',
        pocket: variant == 'wrong pocket' ? Pocket.sats : eur,
      );
      final record = SettlementRecorded(
        settlementId: opaqueId(8),
        payerId: bob,
        payeeId: alice,
        pocket: eur,
        amountDischarged: BigInt.from(variant == 'overpaid' ? 2500 : 2000),
        requestId: switch (variant) {
          'unlinked' => null,
          'unknown' => opaqueId(99),
          _ => opaqueId(1),
        },
        paidSats: variant == 'sats discharge fiat' ? BigInt.from(200000) : null,
        settlementRate: variant == 'sats discharge fiat' ? rate() : null,
      );
      final (preview, after) = _compareSigned(
        [root, bill, request],
        root,
        record,
      );
      expect(preview.addsPayment, isTrue);
      expect(preview.requests[opaqueId(1)]?.remainingAmount, switch (variant) {
        'unlinked' ||
        'unknown' ||
        'wrong direction' ||
        'wrong pocket' => BigInt.from(2000),
        _ => null,
      });
      if (variant == 'sats discharge fiat') {
        expect(
          after.settlements.values.single.record.paidSats,
          BigInt.from(200000),
        );
        expect(after.netBalancesByPocket, isNot(contains(Pocket.sats)));
      }
    });
  }

  for (final resolved in [false, true]) {
    test(
      'preview reallocates four equivalent aliases${resolved ? ' after dispute resolution' : ''}',
      () {
        final root = genesis();
        final bill = sign(
          root,
          expense(amount: BigInt.from(10000), pocket: eur),
        );
        final requests = [
          for (var id = 1; id <= 4; id++) _request(root, bill, id),
        ];
        final evidence = WireLightningEvidence(
          paymentHash: disclosedPaymentHash,
        );
        SettlementRecorded record(int i) => settlement(
          i + 10,
          amount: 2000,
          pocket: eur,
          evidence: evidence,
          requestId: opaqueId(i),
        );
        final aliases = [
          for (var i = 2; i <= 4; i++)
            sign(
              root,
              record(i),
              author: 4,
              parents: [requests[i - 1]],
              minute: 103,
            ),
        ];
        final dispute = sign(
          root,
          SettlementContested(
            settlementOpId: aliases.first.opId,
            reasonCode: 'disputed',
          ),
          parents: [aliases.first],
          minute: 104,
        );
        final resolution = sign(
          root,
          SettlementConfirmed(
            settlementOpId: aliases.first.opId,
            acceptedEvidenceOpId: aliases.first.opId,
          ),
          parents: [dispute],
          minute: 105,
        );
        final (preview, after) = _compareSigned(
          [
            root,
            bill,
            ...requests,
            ...aliases,
            if (resolved) ...[dispute, resolution],
          ],
          root,
          record(1),
        );
        expect(preview.addsPayment, isFalse);
        expect(
          preview.requests.keys,
          unorderedEquals([opaqueId(2), opaqueId(3), opaqueId(4)]),
        );
        expect(after.settlements, hasLength(1));
        if (resolved) {
          expect(
            after.settlements.values.single.verificationStatus,
            VerificationStatus.payeeConfirmed,
          );
        }
      },
    );
  }

  for (final evidence in <WirePaymentEvidence?>[
    null,
    CommittedRefEvidence(
      fieldId: CommitmentFieldId.externalRef,
      commitmentHex: 'e1' * 32,
    ),
    CommittedRefEvidence(
      fieldId: CommitmentFieldId.onChainRef,
      commitmentHex: 'e2' * 32,
      network: BitcoinNetwork.mainnet,
    ),
  ]) {
    test(
      'preview uses the declaration ID for non-Lightning evidence: ${evidence?.runtimeType} ${evidence is CommittedRefEvidence ? evidence.fieldId : ''}',
      () {
        final root = genesis();
        final bill = sign(
          root,
          expense(amount: BigInt.from(10000), pocket: eur),
        );
        final prior = sign(
          root,
          settlement(1, amount: 2000, pocket: eur, evidence: evidence),
          author: 4,
          parents: [bill],
          minute: 103,
        );
        final (preview, after) = _compareSigned(
          [root, bill, prior],
          root,
          settlement(2, amount: 2000, pocket: eur, evidence: evidence),
        );
        expect(preview.addsPayment, isTrue);
        expect(after.settlements, hasLength(2));
        expect(preview.balances[alice], BigInt.from(6000));
      },
    );
  }
}

SignedLedgerOp _request(
  SignedLedgerOp root,
  SignedLedgerOp bill,
  int id, {
  bool reversed = false,
  Pocket? pocket,
}) => sign(
  root,
  SettlementRequested(
    requestId: opaqueId(id),
    creditorId: reversed ? bob : alice,
    debtorId: reversed ? alice : bob,
    pocket: pocket ?? eur,
    amount: BigInt.from(2000),
  ),
  author: reversed ? 4 : 3,
  parents: [bill],
  minute: 102,
);

(RepaymentPreview, GroupProjection) _compareSigned(
  List<SignedLedgerOp> journal,
  SignedLedgerOp root,
  SettlementRecorded record,
) {
  final before = GroupProjector.project(journal);
  final result = before.previewRepayment(
    record,
    authorPublicKey: pubkey(4),
    causalParents: before.appliedTips,
  );
  expect(result, isA<RepaymentPreview>());
  final preview = result as RepaymentPreview;
  final after = GroupProjector.project([
    ...journal,
    sign(
      root,
      record,
      author: 4,
      minute: 110,
      parents: journal
          .where((op) => before.appliedTips.contains(op.opId))
          .toList(),
    ),
  ]);
  expect(
    preview.balances,
    after.netBalancesByPocket[record.pocket],
    reason: 'balances',
  );
  expect(
    _transfers(preview.transfers),
    _transfers(after.simplifyPocketDebts(record.pocket)),
    reason: 'transfers',
  );
  expect(
    _requests(preview.requests),
    _requests(after.openSettlementRequests),
    reason: 'requests',
  );
  return (preview, after);
}

Object _transfers(List<SuggestedTransfer> transfers) => [
  for (final t in transfers) (t.debtorId, t.creditorId, t.pocket, t.amount),
];

Object _requests(Map<String, OpenSettlementRequest> requests) => {
  for (final e in requests.entries)
    e.key: (e.value.op.opId, e.value.remainingAmount),
};
