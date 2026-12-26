import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:ledger/ledger.dart';
import 'package:pay/pay.dart';
import 'package:primitives/primitives.dart';

import 'fixtures.dart';
import 'security_cases.dart';
import 'tricount_cases.dart';

String hexId(SignedLedgerOp op) => op.opId.toHex();

void _checkZeroSum(GroupProjection projection) {
  for (final entry in projection.netBalancesByPocket.entries) {
    same(
      entry.value.values.fold<BigInt>(BigInt.zero, (a, b) => a + b),
      BigInt.zero,
    );
    for (final member in projection.members.keys) {
      same(
        projection
            .explainMemberBalance(member, entry.key)
            .fold<BigInt>(BigInt.zero, (a, b) => a + b.amount),
        balance(projection, member, entry.key),
      );
    }
  }
}

SignedLedgerOp _decode(SignedLedgerOp op) => LedgerOpCodec.decode(
  op.unsignedCoreBytes,
  declaredOpId: op.opId,
  signatureHex: op.signatureHex,
);

void _rejectEvenWhenSigned(String text) {
  final bytes = utf8.encode(text);
  final id = OpId.hash(bytes);
  final signature = encodeLowerHex(
    const Secp256k1Adapter().signBip340(
      secretKey32: fixtureScalar(3),
      message32: id.bytes.toBytes(),
      auxRand32: Uint8List(32),
    ),
  );
  invalid(
    () =>
        LedgerOpCodec.decode(bytes, declaredOpId: id, signatureHex: signature),
  );
}

void ledgerCases(void Function(String, void Function()) check) {
  securityCases(check);
  tricountCases(check);
  check('canonical genesis byte vector and derived group ID', () {
    final root = genesis(bound: false);
    final core = utf8.decode(LedgerOpCodec.encode(root));
    same(
      core,
      '{"authorXOnlyPubkeyHex":"f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f9",'
      '"causalParents":[],"hlc":{"logical":"0","physicalUtcMinute":"100"},'
      '"payload":{"accountingPolicy":"twoPocketFiatPreserved","defaultFiatCurrency":"EUR",'
      '"genesisNonce16":"000102030405060708090a0b0c0d0e0f","members":['
      '{"defaultWeight":"1","id":"m0"},{"defaultWeight":"2","id":"m1"}],"type":"groupCreated"}}',
    );
    same(
      hexId(root),
      'a3574d9868a57e6eae43f6f76b6cc3371089c620bb38f58b430aed450cf87196',
    );
    same(root.groupId.toHex(), hexId(root));
    same(
      LedgerOpCodec.genesisGroupId(
        payload: root.payload as GroupCreated,
        authorXOnlyPubkeyHex: root.authorXOnlyPubkeyHex,
      ),
      root.groupId,
    );
    same(utf8.decode(LedgerOpCodec.encode(_decode(root))), core);
  });

  check(
    'rejects non-canonical, wrong-ID, wrong-signature and hidden plaintext',
    () {
      final root = genesis();
      final core = utf8.decode(root.unsignedCoreBytes);
      _rejectEvenWhenSigned(' $core');
      _rejectEvenWhenSigned(core.replaceFirst('"logical":"0"', '"logical":0'));
      _rejectEvenWhenSigned(
        core.replaceFirst('"logical":"0"', '"logical":"00"'),
      );
      _rejectEvenWhenSigned(
        core.replaceFirst('"logical":"0"', '"logical":"1","logical":"0"'),
      );
      _rejectEvenWhenSigned(
        core.replaceFirst(
          '"members":',
          '"localTitle":"Private title","members":',
        ),
      );
      invalid(
        () => LedgerOpCodec.decode(
          root.unsignedCoreBytes,
          declaredOpId: OpId.fromHex('ff' * 32),
          signatureHex: root.signatureHex,
        ),
      );
      invalid(
        () => LedgerOpCodec.decode(
          root.unsignedCoreBytes,
          declaredOpId: root.opId,
          signatureHex: '00' * 64,
        ),
      );
      final op = sign(root, expense(amount: BigInt.one, pocket: eur));
      _rejectEvenWhenSigned(
        utf8
            .decode(op.unsignedCoreBytes)
            .replaceFirst('"decimals":"2"', '"decimals":"3"'),
      );
    },
  );

  check(
    'wire evidence is a closed projection with exact amounts above 2^53',
    () {
      final root = genesis();
      final amount = BigInt.parse('9007199254740993');
      final evidence = WireLightningEvidence.fromPaymentEvidence(
        LightningEvidence(
          paymentHash: disclosedPaymentHash,
          preimage: '00' * 32,
          amountMsat: amount,
          invoiceTimestampUtc: DateTime.utc(2026, 3, 4),
        ),
      );
      final op = sign(root, expense(amount: amount, evidence: evidence));
      final core = utf8.decode(op.unsignedCoreBytes);
      same(core.contains('"amount":"9007199254740993"'), true);
      same(core.contains('"amountMsat":"9007199254740993"'), true);
      same(
        RegExp('bolt11|invoice|memo|txid', caseSensitive: false).hasMatch(core),
        false,
      );
      final decoded = _decode(op).payload as ExpenseAdded;
      same(decoded.amount, amount);
      same((decoded.evidence! as WireLightningEvidence).amountMsat, amount);
      _rejectEvenWhenSigned(
        core.replaceFirst(
          '"paymentHash":',
          '"bolt11":"lnbc1private512","paymentHash":',
        ),
      );
    },
  );

  check('randomized canonical round trips and arrival permutations', () {
    final random = Random(451);
    final root = genesis();
    final ops = [root];
    var net = BigInt.zero;
    for (var i = 0; i < 14; i++) {
      final amount =
          (BigInt.one << 53) + BigInt.from(random.nextInt(100000) + 1);
      final parents = i % 2 == 0 ? [ops.last] : [ops.last, root];
      final op = sign(
        root,
        expense(amount: amount),
        parents: parents,
        minute: 101 + random.nextInt(20),
      );
      net += amount;
      ops.add(op);
      same(
        utf8.decode(_decode(op).unsignedCoreBytes),
        utf8.decode(op.unsignedCoreBytes),
      );
    }
    final expected = GroupProjector.project(ops).orderedOps
        .map(hexId)
        .join(',');
    for (var i = 0; i < 20; i++) {
      final shuffled = [...ops]..shuffle(random);
      final view = GroupProjector.project(shuffled);
      same(view.orderedOps.map(hexId).join(','), expected);
      same(balance(view, alice, Pocket.sats), net);
      same(balance(view, bob, Pocket.sats), -net);
      _checkZeroSum(view);
    }
  });

  check(
    'missing parent and transitive child are buffered until parent arrives',
    () {
      final root = genesis();
      final member = sign(
        root,
        MemberUpserted(member: LedgerMemberSpec(id: carol)),
      );
      final first = sign(
        root,
        expense(amount: BigInt.two, payer: carol),
        parents: [member],
      );
      final second = sign(
        root,
        expense(amount: BigInt.one),
        parents: [first],
        minute: 99,
      );
      final incomplete = GroupProjector.project([second, root, first]);
      same(incomplete.pendingMissingParentOpIds.contains(first.opId), true);
      same(incomplete.pendingMissingParentOpIds.contains(second.opId), true);
      same(incomplete.pendingMissingParentOpIds.length, 2);
      same(GroupProjector.project([first, second]).genesis, null);
      final complete = GroupProjector.project([first, second, root, member]);
      same(complete.pendingMissingParentOpIds.length, 0);
      same(
        complete.orderedOps.skip(1).map(hexId).join(','),
        [member, first, second].map(hexId).join(','),
      );
      same(balance(complete, carol, Pocket.sats), BigInt.two);
      _checkZeroSum(complete);
    },
  );

  check(
    'fiat and sats pocket isolation, refunds and non-consumption advances',
    () {
      final root = genesis();
      final ops = [
        root,
        sign(root, expense(amount: BigInt.from(100), pocket: eur, t0: rate())),
        sign(
          root,
          expense(
            amount: BigInt.from(25),
            pocket: eur,
            t0: rate(),
            kind: ExpenseKind.refund,
          ),
        ),
        sign(root, expense(amount: BigInt.from(100), pocket: usd)),
        sign(root, expense(amount: BigInt.from(100), pocket: jpy)),
        sign(
          root,
          expense(amount: BigInt.from(100), kind: ExpenseKind.advance),
        ),
      ];
      final view = GroupProjector.project(ops);
      same(balance(view, alice, eur), BigInt.from(75));
      same(balance(view, alice, usd), BigInt.from(100));
      same(balance(view, alice, jpy), BigInt.from(100));
      same(balance(view, alice, Pocket.sats), BigInt.from(100));
      same(view.stayShareByPocket[eur]?[bob], BigInt.from(75));
      same(view.stayShareByPocket.containsKey(Pocket.sats), false);
      final summary = view.timeTravelSummary(rate(price: '20000'));
      same(summary.length, 4);
      same(
        summary
            .firstWhere(
              (line) =>
                  line.originalAmount == BigInt.from(100) && line.pocket == eur,
            )
            .savingsSats,
        BigInt.from(5000),
      );
      same(summary.firstWhere((line) => line.pocket == jpy).currentSats, null);
      _checkZeroSum(view);
    },
  );

  check('sats standard excludes provisional fiat then chooses the smallest concurrent finalization', () {
    final root = genesis(policy: AccountingPolicy.satsStandardAtT0);
    final pending = sign(
      root,
      expense(
        amount: BigInt.from(100),
        pocket: eur,
        t0: rate(finality: RateFinality.provisional),
        occurredAtUtcMinute: CoarseHlc.utcMinute(rate().observedAtUtc),
      ),
    );
    final noRate = sign(root, expense(amount: BigInt.from(90), pocket: eur));
    final a = sign(
      root,
      ExpenseRateFinalized(expenseOpId: pending.opId, rateSnapshot: rate()),
      parents: [pending],
      minute: 110,
    );
    final b = sign(
      root,
      ExpenseRateFinalized(
        expenseOpId: pending.opId,
        rateSnapshot: rate(price: '20000'),
      ),
      parents: [pending],
      minute: 102,
    );
    final later = sign(
      root,
      ExpenseRateFinalized(
        expenseOpId: pending.opId,
        rateSnapshot: rate(price: '1000'),
      ),
      parents: [pending, a],
      minute: 100,
    );
    final before = GroupProjector.project([root, pending, noRate]);
    same(before.provisionalExpenses.length, 2);
    same(before.netBalancesByPocket.isEmpty, true);
    final view = GroupProjector.project([later, b, root, noRate, a, pending]);
    same(view.provisionalExpenses.single.opId, noRate.opId);
    same(
      balance(view, alice, Pocket.sats),
      BigInt.from(a.opId.compareTo(b.opId) < 0 ? 10000 : 5000),
    );
    same(view.finalizedExpenseRates[pending.opId]?.observedAtUtc.second, 0);
    same(view.netBalancesByPocket.containsKey(eur), false);
    _checkZeroSum(view);
  });

  check('finalized fiat conversion remains exact above the JavaScript integer limit', () {
    final root = genesis(policy: AccountingPolicy.satsStandardAtT0);
    final amount = BigInt.parse('9007199254740993');
    final tab = sign(
      root,
      expense(
        amount: amount,
        pocket: eur,
        t0: rate(price: '1000000'),
      ),
    );
    final view = GroupProjector.project([tab, root]);
    same(view.provisionalExpenses.isEmpty, true);
    same(balance(view, alice, Pocket.sats), amount);
    same(view.stayShareByPocket[Pocket.sats]?[bob], amount);
    _checkZeroSum(view);
  });

  check(
    'Hamilton allocates exact large remainders and explicit zero shares',
    () {
      final root = genesis();
      final member = sign(
        root,
        MemberUpserted(member: LedgerMemberSpec(id: carol)),
      );
      final amount = BigInt.parse('9007199254740993');
      final op = sign(
        root,
        expense(
          amount: amount,
          participants: [
            ExpenseShareSpec(memberId: alice, exactShareOverride: BigInt.zero),
            ExpenseShareSpec(memberId: bob),
            ExpenseShareSpec(memberId: carol, weight: 2),
          ],
        ),
        parents: [member],
      );
      final view = GroupProjector.project([root, member, op]);
      same(view.stayShareByPocket[Pocket.sats]?[alice], BigInt.zero);
      same(balance(view, bob, Pocket.sats), -(amount ~/ BigInt.from(3)));
      same(
        balance(view, carol, Pocket.sats),
        -(amount * BigInt.two ~/ BigInt.from(3)),
      );
      same(view.simplifyPocketDebts(Pocket.sats).length, 2);
      _checkZeroSum(view);
    },
  );

  check(
    'debt simplification finds two transfers where greedy would need three',
    () {
      final root = genesis();
      final dan = MemberId('m3');
      final addCarol = sign(
        root,
        MemberUpserted(member: LedgerMemberSpec(id: carol)),
      );
      final addDan = sign(
        root,
        MemberUpserted(member: LedgerMemberSpec(id: dan)),
      );
      final first = sign(
        root,
        expense(
          amount: BigInt.from(8),
          payer: dan,
          participants: [ExpenseShareSpec(memberId: alice)],
        ),
        parents: [addDan],
      );
      final second = sign(
        root,
        expense(
          amount: BigInt.from(5),
          payer: carol,
          participants: [ExpenseShareSpec(memberId: bob)],
        ),
        parents: [addCarol],
      );
      final view = GroupProjector.project([
        root,
        addCarol,
        addDan,
        first,
        second,
      ]);
      final transfers = view.simplifyPocketDebts(Pocket.sats);
      same(transfers.length, 2);
      same(
        transfers
            .firstWhere((transfer) => transfer.debtorId == alice)
            .creditorId,
        dan,
      );
      same(
        transfers.firstWhere((transfer) => transfer.debtorId == bob).creditorId,
        carol,
      );
      _checkZeroSum(view);
    },
  );

  check(
    'debt simplification is bounded and conserves pathological balances',
    () {
      for (final size in [8, 12]) {
        final root = genesis();
        final debts = [
          alice,
          for (var i = 1; i < size; i++) MemberId('m${i + 1}'),
        ];
        final credits = [
          bob,
          for (var i = 0; i < size - 1; i++) MemberId('m${i + size + 1}'),
          if (size > 8) MemberId('m${size * 2}'),
        ];
        final added = [
          for (final id in [...debts.skip(1), ...credits.skip(1)])
            sign(root, MemberUpserted(member: LedgerMemberSpec(id: id))),
        ];
        final parents = [root, ...added];
        // No proper subset of credit magnitudes is divisible by 100, while
        // every debtor magnitude is. No two disjoint components can balance.
        final ops = [
          for (var i = 0; i < debts.length; i++)
            sign(
              root,
              expense(
                payer: credits.first,
                amount: BigInt.from(100 * (i + 1)),
                participants: [ExpenseShareSpec(memberId: debts[i])],
              ),
              parents: parents,
            ),
          for (var i = 1; i < credits.length; i++)
            sign(
              root,
              expense(
                payer: credits[i],
                amount: BigInt.from(100 * i - 1),
                participants: [ExpenseShareSpec(memberId: credits.first)],
              ),
              parents: parents,
            ),
        ];
        final view = GroupProjector.project([...parents, ...ops]);
        final expected = view.netBalancesByPocket[Pocket.sats]!;
        same(expected.length, size + credits.length);
        final watch = Stopwatch()..start();
        final transfers = view.simplifyPocketDebts(Pocket.sats);
        watch.stop();
        if (watch.elapsedMicroseconds >= 20000) {
          throw StateError(
            'Debt simplification took ${watch.elapsedMicroseconds} µs',
          );
        }
        final remaining = Map.of(expected);
        for (final transfer in transfers) {
          same(transfer.amount > BigInt.zero, true);
          remaining[transfer.debtorId] =
              remaining[transfer.debtorId]! + transfer.amount;
          remaining[transfer.creditorId] =
              remaining[transfer.creditorId]! - transfer.amount;
        }
        same(remaining.values.every((v) => v == BigInt.zero), true);
        _checkZeroSum(view);
      }
    },
  );

  check('ledger protocol tokens are bounded lowercase ASCII', () {
    final root = genesis();
    for (final token in ['a', 'bullbitcoin:day', '.-_:', 'a' * 48]) {
      final contest = SettlementContested(
        settlementOpId: root.opId,
        reasonCode: token,
      );
      same(contest.reasonCode, token);
      same(
        (_decode(
                  sign(
                    root,
                    expense(
                      amount: BigInt.one,
                      pocket: eur,
                      t0: rate(source: token),
                    ),
                  ),
                ).payload
                as ExpenseAdded)
            .t0Rate
            ?.btcUsdLeg
            .source,
        token,
      );
    }
    final validCore = utf8.decode(
      sign(
        root,
        expense(amount: BigInt.one, pocket: eur, t0: rate()),
      ).unsignedCoreBytes,
    );
    for (final token in ['', 'A', 'a ', 'a\n', 'é', 'x/y', 'a' * 49]) {
      invalid(
        () => SettlementContested(settlementOpId: root.opId, reasonCode: token),
      );
      if (token.isNotEmpty) {
        invalid(
          () => sign(
            root,
            expense(
              amount: BigInt.one,
              pocket: eur,
              t0: rate(source: token),
            ),
          ),
        );
      }
      _rejectEvenWhenSigned(
        validCore.replaceFirst(
          '"source":"bull"',
          '"source":${jsonEncode(token)}',
        ),
      );
    }
  });

  check(
    'settlement requests never post money and partial/overpayment is exact',
    () {
      final root = genesis();
      final tab = sign(root, expense(amount: BigInt.from(100)));
      final id = opaqueId(44);
      final request = sign(
        root,
        SettlementRequested(
          requestId: id,
          creditorId: alice,
          debtorId: bob,
          pocket: Pocket.sats,
          amount: BigInt.from(100),
        ),
        parents: [tab],
      );
      final first = sign(
        root,
        settlement(1, amount: 40, requestId: id),
        author: 4,
        parents: [request],
      );
      final second = sign(
        root,
        settlement(2, amount: 80, requestId: id),
        author: 4,
        parents: [first],
      );
      final onlyRequest = GroupProjector.project([root, tab, request]);
      same(balance(onlyRequest, alice, Pocket.sats), BigInt.from(100));
      same(
        onlyRequest.openSettlementRequests[id]?.remainingAmount,
        BigInt.from(100),
      );
      final partial = GroupProjector.project([root, tab, request, first]);
      same(balance(partial, alice, Pocket.sats), BigInt.from(60));
      same(
        partial.openSettlementRequests[id]?.remainingAmount,
        BigInt.from(60),
      );
      final complete = GroupProjector.project([
        root,
        tab,
        request,
        first,
        second,
      ]);
      same(balance(complete, alice, Pocket.sats), BigInt.from(-20));
      same(complete.openSettlementRequests.isEmpty, true);
      _checkZeroSum(complete);
    },
  );

  check(
    'Lightning dedup matches the complete tuple and inherits matching proof',
    () {
      final root = genesis();
      final hashOnly = WireLightningEvidence(paymentHash: disclosedPaymentHash);
      final proof = WireLightningEvidence(
        paymentHash: disclosedPaymentHash,
        preimage: '00' * 32,
      );
      final candidates = [
        for (var i = 1; i <= 5; i++)
          sign(root, settlement(i, evidence: hashOnly)),
      ]..sort((a, b) => a.opId.compareTo(b.opId));
      final base = candidates.first;
      SignedLedgerOp? withProof;
      for (var i = 6; i < 25; i++) {
        final op = sign(root, settlement(i, evidence: proof));
        if (base.opId.compareTo(op.opId) < 0) {
          withProof = op;
          break;
        }
      }
      final reference = CommittedRefEvidence(
        fieldId: CommitmentFieldId.onChainRef,
        network: BitcoinNetwork.mainnet,
        vout: 1,
        commitmentHex: 'be' * 32,
      );
      final distinct = [
        sign(root, settlement(30, evidence: hashOnly, amount: 11)),
        sign(root, settlement(31, evidence: hashOnly, reverse: true)),
        sign(root, settlement(32, evidence: hashOnly, pocket: eur)),
        sign(root, settlement(33, evidence: reference)),
        sign(root, settlement(34, evidence: reference)),
        sign(root, settlement(35)),
        sign(root, settlement(36)),
      ];
      final view = GroupProjector.project([
        withProof!,
        ...distinct,
        root,
        base,
      ]);
      same(view.settlements.length, 8);
      same(
        view.settlements[base.opId]?.verificationStatus,
        VerificationStatus.preimageVerified,
      );
      same(view.settlements[withProof.opId], null);
      same(balance(view, alice, Pocket.sats), BigInt.from(-51));
      same(balance(view, alice, eur), BigInt.from(-10));
      _checkZeroSum(view);
    },
  );

  check(
    'counterparty contest, evidence-backed confirmation, withdrawal and void',
    () {
      final root = genesis();
      final tab = sign(root, expense(amount: BigInt.from(100)));
      final evidence = WireLightningEvidence(paymentHash: disclosedPaymentHash);
      final record = sign(
        root,
        settlement(1, evidence: evidence),
        author: 4,
        parents: [tab],
      );
      final forged = sign(
        root,
        SettlementConfirmed(settlementOpId: record.opId),
        author: 5,
        parents: [record],
      );
      final contest = sign(
        root,
        SettlementContested(
          settlementOpId: record.opId,
          reasonCode: 'not-received',
        ),
        parents: [record],
      );
      final tooEarly = sign(
        root,
        SettlementConfirmed(settlementOpId: record.opId),
        parents: [contest],
      );
      final confirm = sign(
        root,
        SettlementConfirmed(
          settlementOpId: record.opId,
          acceptedEvidenceOpId: record.opId,
        ),
        parents: [tooEarly],
      );
      final withdraw = sign(
        root,
        SettlementWithdrawn(settlementOpId: record.opId),
        author: 4,
        parents: [contest],
      );
      final voidTab = sign(
        root,
        OpVoided(targetOpId: tab.opId),
        parents: [tab],
      );
      final ignoredVoid = sign(
        root,
        OpVoided(targetOpId: record.opId),
        author: 4,
        parents: [confirm],
      );
      final initial = [root, tab, record, forged];
      same(
        balance(GroupProjector.project(initial), alice, Pocket.sats),
        BigInt.from(90),
      );
      final dispute = GroupProjector.project([...initial, contest, tooEarly]);
      same(
        dispute.contestedSettlements[record.opId]?.contestReasonCode,
        'not-received',
      );
      same(balance(dispute, alice, Pocket.sats), BigInt.from(100));
      final accepted = GroupProjector.project([
        ...initial,
        contest,
        confirm,
        tooEarly,
        ignoredVoid,
      ]);
      same(
        accepted.settlements[record.opId]?.verificationStatus,
        VerificationStatus.payeeConfirmed,
      );
      same(balance(accepted, alice, Pocket.sats), BigInt.from(90));
      final withdrawn = GroupProjector.project([
        ...initial,
        contest,
        withdraw,
        voidTab,
      ]);
      same(withdrawn.settlements[record.opId]?.isPosted, false);
      same(withdrawn.voidedOpIds.contains(tab.opId), true);
      same(balance(withdrawn, alice, Pocket.sats), BigInt.zero);
      _checkZeroSum(accepted);
      _checkZeroSum(withdrawn);
    },
  );

  check('a confirmation cannot revive a causally closed settlement', () {
    final root = genesis();
    final record = sign(root, settlement(1), author: 4);
    final confirmation = SettlementConfirmed(settlementOpId: record.opId);
    final concurrent = sign(root, confirmation, parents: [record]);
    for (final removal in [
      SettlementWithdrawn(settlementOpId: record.opId),
      OpVoided(targetOpId: record.opId),
    ]) {
      final removed = sign(root, removal, author: 4, parents: [record]);
      final intermediate = sign(
        root,
        expense(amount: BigInt.from(100)),
        parents: [removed],
      );
      final late = sign(root, confirmation, parents: [intermediate]);
      final closed = [root, record, removed, intermediate, late];
      final view = GroupProjector.project(closed.reversed);
      same(view.settlements[record.opId]?.isPosted, false);
      same(balance(view, alice, Pocket.sats), BigInt.from(100));
      final confirmed = GroupProjector.project([...closed, concurrent]);
      same(confirmed.settlements[record.opId]?.isPosted, true);
      same(balance(confirmed, alice, Pocket.sats), BigInt.from(90));
    }
  });

  check('closing one equivalent declaration leaves a known alias live', () {
    final root = genesis();
    final evidence = WireLightningEvidence(paymentHash: disclosedPaymentHash);
    final original = sign(root, settlement(1, evidence: evidence), author: 4);
    final alias = sign(root, settlement(2, evidence: evidence), author: 4);
    final withdraw = sign(
      root,
      SettlementWithdrawn(settlementOpId: original.opId),
      author: 4,
      parents: [original],
    );
    final confirm = sign(
      root,
      SettlementConfirmed(settlementOpId: original.opId),
      parents: [withdraw, alias],
    );
    final view = GroupProjector.project([
      confirm,
      alias,
      withdraw,
      original,
      root,
    ]);
    same(view.settlements.values.single.isPosted, true);
    same(
      view.settlements.values.single.verificationStatus,
      VerificationStatus.payeeConfirmed,
    );
  });
}
