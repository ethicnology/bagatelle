import 'dart:typed_data';

import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';

import 'fixtures.dart';

MemberUpserted _member(MemberId id, [int? key, int weight = 1]) =>
    MemberUpserted(
      member: LedgerMemberSpec(
        id: id,
        authorXOnlyPubkeyHex: key == null ? null : pubkey(key),
        defaultWeight: weight,
      ),
    );

void securityCases(void Function(String, void Function()) check) {
  check('claim-only keys cannot post or alter financial operations', () {
    final root = genesis(inviteeReserved: true);
    final tab = sign(root, expense(payer: bob, amount: BigInt.from(100)));
    final record = sign(root, settlement(1, reverse: true));
    final byReservation = [
      sign(root, expense(payer: bob, amount: BigInt.one), author: 4),
      sign(root, settlement(2), author: 4),
      sign(root, SettlementConfirmed(settlementOpId: record.opId), author: 4),
      sign(root, OpVoided(targetOpId: tab.opId), author: 4),
      sign(
        root,
        SettlementConfirmed(settlementOpId: record.opId),
        author: 4,
        parents: [record],
      ),
      sign(root, OpVoided(targetOpId: tab.opId), author: 4, parents: [tab]),
    ];
    final before = GroupProjector.project([root, tab, record]);
    final after = GroupProjector.project([root, ...byReservation, tab, record]);
    same(after.settlements.length, 1);
    same(
      after.settlements.values.single.verificationStatus,
      before.settlements.values.single.verificationStatus,
    );
    same(after.voidedOpIds.isEmpty, true);
    same(
      balance(after, alice, Pocket.sats),
      balance(before, alice, Pocket.sats),
    );
    same(after.members[bob]?.authorXOnlyPubkeyHex, null);
    final claim = sign(root, _member(bob, 5, 2), author: 4);
    final bill = sign(
      root,
      expense(payer: bob, amount: BigInt.two),
      author: 5,
      parents: [claim],
    );
    final rotated = GroupProjector.project([bill, root, claim]);
    same(rotated.members[bob]?.authorXOnlyPubkeyHex, pubkey(5));
    same(rotated.members[bob]?.claimXOnlyPubkeyHex, null);
    final reuse = sign(root, _member(carol, 4));
    final self = sign(root, _member(bob, 4, 2), author: 4);
    final noReuse = GroupProjector.project([reuse, self, root]);
    same(noReuse.members[carol], null);
    same(noReuse.members[bob]?.authorXOnlyPubkeyHex, null);
  });

  check('genesis encodes only one key role per member', () {
    final root = genesis(inviteeReserved: true);
    final decoded = LedgerOpCodec.decode(
      root.unsignedCoreBytes,
      declaredOpId: root.opId,
      signatureHex: root.signatureHex,
    );
    final slot = (decoded.payload as GroupCreated).members.last;
    same(decoded.opId, root.opId);
    same(slot.authorXOnlyPubkeyHex, null);
    same(slot.claimXOnlyPubkeyHex, pubkey(4));
    invalid(
      () => LedgerMemberSpec(
        id: bob,
        authorXOnlyPubkeyHex: pubkey(5),
        claimXOnlyPubkeyHex: pubkey(4),
      ),
    );
    invalid(
      () => LedgerMemberSpec(
        id: bob,
        claimXOnlyPubkeyHex: pubkey(4).toUpperCase(),
      ),
    );
  });

  check('transitive creator witness wins over a smaller sibling claim', () {
    final root = genesis(inviteeReserved: true);
    final joined = sign(root, _member(bob, 5, 2), author: 4);
    final sibling = [
      for (var minute = 102; minute < 134; minute++)
        sign(root, _member(bob, 6, 2), author: 4, minute: minute),
    ].firstWhere((op) => op.opId.compareTo(joined.opId) < 0);
    final bridge = sign(
      root,
      expense(
        payer: bob,
        amount: BigInt.two,
        participants: [ExpenseShareSpec(memberId: alice)],
      ),
      author: 5,
      parents: [joined],
    );
    final witness = sign(root, expense(amount: BigInt.one), parents: [bridge]);
    final rivalView = GroupProjector.project([root, joined, sibling]);
    same(rivalView.members[bob]?.authorXOnlyPubkeyHex, pubkey(6));
    final view = GroupProjector.project([
      sibling,
      bridge,
      witness,
      joined,
      root,
    ]);
    same(view.members[bob]?.authorXOnlyPubkeyHex, pubkey(5));
    same(view.appliedTips.single, witness.opId);
    final mergedWitness = sign(
      root,
      expense(amount: BigInt.from(4)),
      minute: 150,
      parents: [witness, sibling],
    );
    final merged = GroupProjector.project([
      mergedWitness,
      sibling,
      bridge,
      witness,
      joined,
      root,
    ]);
    same(merged.members[bob]?.authorXOnlyPubkeyHex, pubkey(5));
    same(
      merged
          .explainMemberBalance(bob, Pocket.sats)
          .any((line) => line.opId == bridge.opId),
      true,
    );
    same(balance(merged, bob, Pocket.sats), BigInt.from(-3));
    final secondWitness = sign(
      root,
      expense(amount: BigInt.one),
      minute: 102,
      parents: [sibling],
    );
    same(
      GroupProjector.project([
        root,
        joined,
        sibling,
        bridge,
        witness,
        secondWitness,
      ]).members[bob]?.authorXOnlyPubkeyHex,
      pubkey(5),
    );
    final earlierWitness = sign(
      root,
      expense(amount: BigInt.one),
      minute: 100,
      parents: [sibling],
    );
    same(
      GroupProjector.project([
        root,
        joined,
        sibling,
        bridge,
        witness,
        earlierWitness,
      ]).members[bob]?.authorXOnlyPubkeyHex,
      pubkey(6),
    );
    final rotatedCreator = sign(root, _member(alice, 7));
    final staleWitness = sign(
      root,
      expense(amount: BigInt.one),
      parents: [rotatedCreator, bridge],
    );
    final afterRotation = [
      root,
      joined,
      sibling,
      bridge,
      rotatedCreator,
      staleWitness,
    ];
    same(
      GroupProjector.project(afterRotation).members[bob]?.authorXOnlyPubkeyHex,
      pubkey(6),
    );
    final liveWitness = sign(
      root,
      expense(amount: BigInt.one),
      author: 7,
      parents: [rotatedCreator, bridge],
    );
    same(
      GroupProjector.project([...afterRotation, liveWitness])
          .members[bob]
          ?.authorXOnlyPubkeyHex,
      pubkey(5),
    );
  });

  check('genesis invitee can bind and author dependent expenses', () {
    final root = genesis(inviteeBound: false);
    final claim = sign(root, _member(bob, 4), author: 4);
    final bill = sign(
      root,
      expense(amount: BigInt.two),
      author: 4,
      parents: [claim],
    );
    final view = GroupProjector.project([bill, root, claim]);
    same(view.members[bob]?.authorXOnlyPubkeyHex, pubkey(4));
    same(balance(view, alice, Pocket.sats), BigInt.two);
  });

  for (final midTrip in [false, true]) {
    check(
      'creator witness protects an open ${midTrip ? 'added' : 'genesis'} slot',
      () {
        final root = genesis(inviteeBound: midTrip);
        final slot = midTrip ? carol : bob;
        final origin = midTrip ? sign(root, _member(slot)) : root;
        final joined = sign(
          root,
          _member(slot, 5),
          author: 5,
          parents: [origin],
        );
        final rivalKey = pubkey(6);
        final rivalPayload = _member(slot, 6);
        final rivalMinute = Iterable<int>.generate(256, (i) => 102 + i)
            .firstWhere((minute) {
              final core = LedgerOpCodec.encodeUnsignedCore(
                groupId: root.groupId,
                causalParents: [origin.opId],
                hlc: CoarseHlc(minute, 0),
                authorXOnlyPubkeyHex: rivalKey,
                payload: rivalPayload,
              );
              return OpId.hash(core).compareTo(joined.opId) < 0;
            });
        final rival = sign(
          root,
          rivalPayload,
          author: 6,
          minute: rivalMinute,
          parents: [origin],
        );
        final bill = sign(
          root,
          expense(
            payer: slot,
            amount: BigInt.two,
            participants: [ExpenseShareSpec(memberId: alice)],
          ),
          author: 5,
          parents: [joined],
        );
        final witness = sign(
          root,
          expense(amount: BigInt.one),
          parents: [bill],
        );
        final merged = sign(
          root,
          expense(amount: BigInt.one),
          minute: 99,
          parents: [witness, rival],
        );
        final common = [root, origin, joined, rival, bill];
        same(
          GroupProjector.project(common).members[slot]?.authorXOnlyPubkeyHex,
          pubkey(6),
        );
        for (final ops in [
          [...common, witness],
          [merged, witness, ...common.reversed],
        ]) {
          final view = GroupProjector.project(ops);
          same(view.members[slot]?.authorXOnlyPubkeyHex, pubkey(5));
          same(
            view
                .explainMemberBalance(slot, Pocket.sats)
                .singleWhere((line) => line.opId == bill.opId)
                .amount,
            BigInt.two,
          );
        }
      },
    );
  }

  check(
    'alias redaction rejects an old key but allows the same active member',
    () {
      final root = genesis();
      const field = CommitmentFieldId.memberAlias;
      final alias = sign(
        root,
        MemberUpserted(
          member: _member(bob, 4, 2).member,
          aliasCommitmentHex: 'aa' * 32,
        ),
      );
      final rotate = sign(root, _member(alice, 7), parents: [alias]);
      final redact = EvidenceRedacted(targetOpId: alias.opId, fieldId: field);
      final stale = sign(root, redact, parents: [rotate]);
      final live = sign(root, redact, author: 7, parents: [rotate]);
      final common = [root, alias, rotate, stale];
      same(GroupProjector.project(common).redactedFields.isEmpty, true);
      same(
        GroupProjector.project([...common, live])
            .redactedFields[alias.opId]
            ?.single,
        field,
      );
    },
  );

  check('a removed declaration cannot keep a live alias disputed', () {
    final root = genesis();
    final proof = WireLightningEvidence(paymentHash: disclosedPaymentHash);
    final record = sign(root, settlement(1, evidence: proof), author: 4);
    final alias = sign(root, settlement(2, evidence: proof), author: 4);
    final contest = SettlementContested(
      settlementOpId: record.opId,
      reasonCode: 'not-received',
    );
    final early = sign(root, contest, parents: [record]);
    for (final removal in [
      SettlementWithdrawn(settlementOpId: record.opId),
      OpVoided(targetOpId: record.opId),
    ]) {
      final removed = sign(root, removal, author: 4, parents: [early]);
      final late = sign(root, contest, parents: [removed]);
      final confirm = sign(
        root,
        SettlementConfirmed(settlementOpId: alias.opId),
        parents: [alias, late],
      );
      final view = GroupProjector.project([
        confirm,
        late,
        removed,
        early,
        alias,
        record,
        root,
      ]);
      same(
        view.settlements.values.single.verificationStatus,
        VerificationStatus.payeeConfirmed,
      );
      same(view.settlements.values.single.isPosted, true);
    }
  });

  check(
    'a preferred claim cannot promote an ancestor that lost another seat',
    () {
      final root = genesis(inviteeReserved: true, secondInviteeReserved: true);
      final accepted = sign(root, _member(bob, 5, 2), author: 4);
      final rival = [
        for (var minute = 102; minute < 150; minute++)
          sign(root, _member(bob, 6, 2), author: 4, minute: minute),
      ].firstWhere((op) => op.opId.compareTo(accepted.opId) < 0);
      final endorsedFirst = sign(
        root,
        expense(amount: BigInt.one),
        minute: 101,
        parents: [accepted],
      );
      final related = sign(
        root,
        _member(carol, 9),
        author: 8,
        parents: [rival],
      );
      final other = sign(root, _member(carol, 10), author: 8);
      final endorsedSecond = sign(
        root,
        expense(amount: BigInt.one),
        minute: 151,
        parents: [related],
      );
      final view = GroupProjector.project([
        endorsedSecond,
        other,
        related,
        rival,
        endorsedFirst,
        accepted,
        root,
      ]);
      same(view.members[bob]?.authorXOnlyPubkeyHex, pubkey(5));
      same(view.members[carol]?.authorXOnlyPubkeyHex, pubkey(9));
      same(view.appliedTips.contains(rival.opId), false);
    },
  );

  check('creator cannot overwrite a bound member or bind a duplicate key', () {
    final root = genesis();
    final overwrite = sign(root, _member(bob, 5));
    final duplicate = sign(root, _member(carol, 3));
    final view = GroupProjector.project([overwrite, root, duplicate]);
    same(view.members[bob]?.authorXOnlyPubkeyHex, pubkey(4));
    same(view.members[carol], null);
  });

  check(
    'creator cannot bind someone else’s key to an unclaimed genesis slot',
    () {
      final root = genesis(inviteeBound: false);
      final wrong = sign(root, _member(bob, 5));
      final view = GroupProjector.project([root, wrong]);
      same(view.members[bob]?.authorXOnlyPubkeyHex, null);
    },
  );

  check('genesis itself cannot bind one key to two member slots', () {
    final key = pubkey(3);
    invalid(
      () => GroupCreated(
        genesisNonce16: opaqueId(12),
        accountingPolicy: AccountingPolicy.twoPocketFiatPreserved,
        defaultFiatCurrency: Currency.eur,
        members: [
          LedgerMemberSpec(id: alice, authorXOnlyPubkeyHex: key),
          LedgerMemberSpec(id: bob, authorXOnlyPubkeyHex: key),
        ],
        hlc: CoarseHlc(100, 0),
      ),
    );
  });

  check('a causal old key cannot rebind a competing slot history', () {
    final root = genesis();
    final change = sign(root, _member(bob, 5), author: 4, minute: 102);
    final stale = sign(root, _member(bob, 6), author: 4, minute: 103);
    final view = GroupProjector.project([stale, root, change]);
    final winner = change.opId.compareTo(stale.opId) < 0 ? change : stale;
    same(
      view.members[bob]?.authorXOnlyPubkeyHex,
      (winner.payload as MemberUpserted).member.authorXOnlyPubkeyHex,
    );
  });

  check('competing same-state claims use op ID, not HLC', () {
    final root = genesis(inviteeBound: false);
    final early = sign(root, _member(bob, 4), author: 4, minute: 0);
    final later = [
      for (var minute = 101; minute < 117; minute++)
        sign(root, _member(bob, 5), author: 5, minute: minute),
    ].firstWhere((op) => op.opId.compareTo(early.opId) < 0);
    for (final ops in [
      [early, later, root],
      [root, later, early],
    ]) {
      same(
        GroupProjector.project(ops).members[bob]?.authorXOnlyPubkeyHex,
        pubkey(5),
      );
    }
  });

  check('only the creator’s causally current key can add bound slots', () {
    final root = genesis();
    final rotate = sign(root, _member(alice, 7));
    final wrong = sign(root, _member(carol, 5), parents: [rotate]);
    final add = sign(root, _member(carol), author: 7, parents: [wrong]);
    final weight = sign(
      root,
      _member(carol, null, 3),
      author: 4,
      parents: [add],
    );
    final claim = sign(
      root,
      _member(carol, 8, 3),
      author: 8,
      parents: [weight],
    );
    same(GroupProjector.project([root, rotate, wrong]).members[carol], null);
    final view = GroupProjector.project([
      claim,
      weight,
      root,
      add,
      wrong,
      rotate,
    ]);
    same(view.members[carol]?.authorXOnlyPubkeyHex, pubkey(8));
    same(view.members[carol]?.defaultWeight, 3);
  });

  check('unbound or not-yet-causal keys cannot add expenses', () {
    final root = genesis(inviteeBound: false);
    final claim = sign(root, _member(bob, 4), author: 4);
    final expenseWithoutClaim = sign(
      root,
      expense(amount: BigInt.one),
      author: 4,
    );
    final strangerExpense = sign(
      root,
      expense(amount: BigInt.two),
      author: 5,
      parents: [claim],
    );
    final view = GroupProjector.project([
      claim,
      root,
      expenseWithoutClaim,
      strangerExpense,
    ]);
    same(view.netBalancesByPocket.isEmpty, true);
  });

  check('unbound keys cannot finalize a member expense', () {
    final root = genesis();
    final time = DateTime.utc(2026, 1, 2);
    final bill = sign(
      root,
      expense(
        amount: BigInt.one,
        pocket: eur,
        occurredAtUtcMinute: CoarseHlc.utcMinute(time),
      ),
    );
    final quote = sign(
      root,
      ExpenseRateFinalized(
        expenseOpId: bill.opId,
        rateSnapshot: rate(observedAt: time),
      ),
      author: 5,
      parents: [bill],
    );
    same(
      GroupProjector.project([quote, bill, root]).finalizedExpenseRates.isEmpty,
      true,
    );
  });

  check(
    'finalization accepts T0 backfill but rejects implausible quote times',
    () {
      final root = genesis();
      final time = DateTime.utc(2026, 1, 2);
      final bill = sign(
        root,
        expense(
          amount: BigInt.one,
          pocket: eur,
          occurredAtUtcMinute: CoarseHlc.utcMinute(time),
        ),
      );
      SignedLedgerOp quote(DateTime observed) => sign(
        root,
        ExpenseRateFinalized(
          expenseOpId: bill.opId,
          rateSnapshot: rate(observedAt: observed),
        ),
        parents: [bill],
      );
      for (final date in [DateTime.utc(1970), DateTime.utc(9999)]) {
        same(
          GroupProjector.project([quote(date), root, bill])
              .finalizedExpenseRates
              .isEmpty,
          true,
        );
      }
      final backfill = time.subtract(const Duration(days: 7));
      same(
        GroupProjector.project([quote(backfill), root, bill])
            .finalizedExpenseRates[bill.opId]
            ?.observedAtUtc,
        backfill,
      );
    },
  );

  check('only the bound creditor can request settlement', () {
    final root = genesis();
    final request = SettlementRequested(
      requestId: opaqueId(1),
      creditorId: alice,
      debtorId: bob,
      pocket: Pocket.sats,
      amount: BigInt.one,
    );
    final debtorRequest = sign(root, request, author: 4);
    final creditorRequest = sign(root, request, minute: 102);
    final strangerRequest = sign(root, request, author: 5);
    same(
      GroupProjector.project([
        root,
        strangerRequest,
        debtorRequest,
        creditorRequest,
      ]).openSettlementRequests[request.requestId]?.op.opId,
      creditorRequest.opId,
    );
  });

  check(
    'neither unbound nor bound third-party writers can record settlement',
    () {
      final root = genesis();
      final third = sign(root, _member(carol, 6));
      final stranger = sign(root, settlement(1), author: 5);
      final unrelated = sign(root, settlement(2), author: 6, parents: [third]);
      final view = GroupProjector.project([unrelated, root, stranger, third]);
      same(view.settlements.isEmpty, true);
      same(view.netBalancesByPocket.isEmpty, true);
    },
  );

  check('counterparty can contest or confirm after later causal key claim', () {
    final root = genesis(inviteeBound: false);
    final record = sign(root, settlement(1));
    final claim = sign(root, _member(bob, 4), author: 4, parents: [record]);
    final contest = sign(
      root,
      SettlementContested(settlementOpId: record.opId, reasonCode: 'disputed'),
      author: 4,
      parents: [claim],
    );
    final confirm = sign(
      root,
      SettlementConfirmed(settlementOpId: record.opId),
      author: 4,
      parents: [claim],
    );
    final before = GroupProjector.project([root, record, contest, confirm]);
    same(
      before.settlements[record.opId]?.verificationStatus,
      VerificationStatus.none,
    );
    final contested = GroupProjector.project([contest, claim, record, root]);
    same(contested.contestedSettlements[record.opId]?.isPosted, false);
    final confirmed = GroupProjector.project([confirm, claim, record, root]);
    same(
      confirmed.settlements[record.opId]?.verificationStatus,
      VerificationStatus.payeeConfirmed,
    );
    same(balance(confirmed, bob, Pocket.sats), BigInt.from(10));
  });

  check('Lightning declaration removal requires the current declarer key', () {
    final root = genesis();
    final evidence = WireLightningEvidence(paymentHash: disclosedPaymentHash);
    final aliceRecord = sign(root, settlement(1, evidence: evidence));
    final bobRecord = sign(root, settlement(2, evidence: evidence), author: 4);
    final rotate = sign(root, _member(alice, 7), parents: [aliceRecord]);
    final wrongVoid = sign(
      root,
      OpVoided(targetOpId: bobRecord.opId),
      author: 7,
      parents: [rotate, bobRecord],
    );
    final staleVoid = sign(
      root,
      OpVoided(targetOpId: aliceRecord.opId),
      parents: [rotate],
    );
    final common = [root, aliceRecord, bobRecord, rotate, wrongVoid, staleVoid];
    same(GroupProjector.project(common).voidedOpIds.isEmpty, true);
    final validVoid = sign(
      root,
      OpVoided(targetOpId: aliceRecord.opId),
      author: 7,
      parents: [rotate],
    );
    final view = GroupProjector.project([...common, validVoid]);
    same(view.voidedOpIds.single, aliceRecord.opId);
  });

  check(
    'removing one Lightning declaration never closes a live peer alias',
    () {
      final root = genesis();
      final evidence = WireLightningEvidence(paymentHash: disclosedPaymentHash);
      final aliceRecord = sign(root, settlement(1, evidence: evidence));
      final bobRecord = sign(
        root,
        settlement(2, evidence: evidence),
        author: 4,
      );
      final common = [root, aliceRecord, bobRecord];
      for (final LedgerOpPayload removal in [
        OpVoided(targetOpId: aliceRecord.opId),
        SettlementWithdrawn(settlementOpId: aliceRecord.opId),
      ]) {
        final remove = sign(root, removal, parents: [aliceRecord]);
        final view = GroupProjector.project([remove, ...common]);
        same(view.settlements.values.single.isPosted, true);
        same(view.settlements.keys.single, bobRecord.opId);
        same(balance(view, bob, Pocket.sats), BigInt.from(10));
        final withdrawLast = sign(
          root,
          SettlementWithdrawn(settlementOpId: bobRecord.opId),
          author: 4,
          parents: [bobRecord],
        );
        final closed = GroupProjector.project([
          remove,
          ...common,
          withdrawLast,
        ]);
        same(closed.settlements.values.single.isPosted, false);
        same(balance(closed, bob, Pocket.sats), BigInt.zero);
      }
    },
  );

  check('expense redaction follows current author and payer bindings', () {
    final root = genesis();
    const field = CommitmentFieldId.label;
    final bill = sign(
      root,
      expense(
        amount: BigInt.one,
        payer: bob,
        participants: [ExpenseShareSpec(memberId: alice)],
        labelCommitmentHex: 'bb' * 32,
      ),
    );
    final rotate = sign(root, _member(alice, 7), parents: [bill]);
    final removal = EvidenceRedacted(targetOpId: bill.opId, fieldId: field);
    final stale = sign(root, removal, parents: [rotate]);
    final common = [root, bill, rotate, stale];
    same(GroupProjector.project(common).redactedFields.isEmpty, true);
    final payer = sign(root, removal, author: 4, parents: [rotate]);
    final view = GroupProjector.project([...common, payer]);
    same(view.redactedFields[bill.opId]?.single, field);
    same(balance(view, bob, Pocket.sats), BigInt.one);
  });

  check(
    'confirmation posts once despite concurrent, older-clock or later removal',
    () {
      final root = genesis();
      final proof = WireLightningEvidence(paymentHash: disclosedPaymentHash);
      final record = sign(root, settlement(1, evidence: proof), author: 4);
      final alias = sign(root, settlement(2, evidence: proof));
      final confirm = sign(
        root,
        SettlementConfirmed(settlementOpId: record.opId),
        parents: [record],
      );
      final concurrentVoid = sign(
        root,
        OpVoided(targetOpId: record.opId),
        author: 4,
        parents: [record],
        minute: 103,
      );
      final concurrentWithdraw = sign(
        root,
        SettlementWithdrawn(settlementOpId: record.opId),
        author: 4,
        parents: [record],
        minute: 99,
      );
      final laterAliasVoid = sign(
        root,
        OpVoided(targetOpId: alias.opId),
        parents: [alias, confirm],
      );
      final laterWithdraw = sign(
        root,
        SettlementWithdrawn(settlementOpId: record.opId),
        author: 4,
        parents: [confirm],
        minute: 98,
      );
      for (final removals in [
        [concurrentVoid],
        [concurrentWithdraw],
        [laterAliasVoid, laterWithdraw],
        [concurrentVoid, concurrentWithdraw, laterAliasVoid, laterWithdraw],
      ]) {
        final view = GroupProjector.project([
          ...removals,
          confirm,
          alias,
          record,
          root,
        ]);
        same(
          view.settlements.values.single.verificationStatus,
          VerificationStatus.payeeConfirmed,
        );
        same(view.voidedOpIds.isEmpty, true);
        same(balance(view, bob, Pocket.sats), BigInt.from(10));
      }
    },
  );

  check('expense void follows current author and payer bindings', () {
    final root = genesis();
    final bill = sign(
      root,
      expense(
        amount: BigInt.one,
        payer: bob,
        participants: [ExpenseShareSpec(memberId: alice)],
      ),
    );
    final rotate = sign(root, _member(alice, 7), parents: [bill]);
    final stale = sign(
      root,
      OpVoided(targetOpId: bill.opId),
      parents: [rotate],
    );
    final unrelated = sign(
      root,
      OpVoided(targetOpId: bill.opId),
      author: 6,
      parents: [rotate],
    );
    final common = [root, bill, rotate, stale, unrelated];
    same(GroupProjector.project(common).voidedOpIds.isEmpty, true);
    for (final key in [4, 7]) {
      final removal = sign(
        root,
        OpVoided(targetOpId: bill.opId),
        author: key,
        parents: [rotate],
      );
      same(
        GroupProjector.project([...common, removal]).voidedOpIds.single,
        bill.opId,
      );
    }
  });

  check('detachable values enforce the UTF-8 byte cap and stay lossless', () {
    FieldOpening opening(String value) => FieldOpening(
      fieldId: CommitmentFieldId.label,
      salt32: Uint8List(32),
      value: value,
    );
    same(opening('é' * 128).value, 'é' * 128);
    invalid(() => opening('${'é' * 128}a'));
  });

  check('detachable values reject raw BOLT11 tokens across known networks', () {
    for (final hrp in ['lnbc', 'lntb', 'lnbcrt', 'lnsb', 'lntbs']) {
      final token = '${hrp}123u1qqqqqqqqq'.toUpperCase();
      invalid(
        () => FieldOpening.fresh(
          fieldId: CommitmentFieldId.label,
          value: 'Invoice: lightning:$token',
        ),
      );
    }
  });
}
