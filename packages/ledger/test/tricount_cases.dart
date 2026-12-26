import 'dart:convert';
import 'dart:typed_data';

import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';

import 'fixtures.dart';

final lucas = MemberId('m4');

ExpenseUpdated edit(
  SignedLedgerOp bill, {
  SignedLedgerOp? replaces,
  int amount = 25,
  MemberId? payer,
  MemberId? participant,
  Pocket pocket = Pocket.sats,
  int occurredAtUtcMinute = 99,
  ExpenseCategory category = ExpenseCategory.food,
  String? labelCommitmentHex,
  WirePaymentEvidence? evidence,
}) => ExpenseUpdated(
  targetExpenseOpId: bill.opId,
  replacesOpId: (replaces ?? bill).opId,
  kind: ExpenseKind.expense,
  pocket: pocket,
  amount: BigInt.from(amount),
  payerId: payer ?? alice,
  participants: [ExpenseShareSpec(memberId: participant ?? bob)],
  occurredAtUtcMinute: occurredAtUtcMinute,
  category: category,
  labelCommitmentHex: labelCommitmentHex,
  evidence: evidence,
);

void tricountCases(void Function(String, void Function()) check) {
  check('linear edits replace balances, spending and explanations once', () {
    final root = genesis();
    final bill = sign(root, expense(amount: BigInt.one));
    final first = sign(root, edit(bill), author: 4, parents: [bill]);
    final second = sign(
      root,
      edit(
        bill,
        replaces: first,
        amount: 31,
        category: ExpenseCategory.lodging,
      ),
      author: 4,
      parents: [first],
    );
    final view = GroupProjector.project([second, bill, first, root]);
    final row = view.expenses.single;
    same(row.rootOpId, bill.opId);
    same(row.effectiveOpId, second.opId);
    same(row.createdByMemberId, alice);
    same(row.lastEditedByMemberId, bob);
    same(row.revisionCount, 3);
    same(row.category, ExpenseCategory.lodging);
    same(balance(view, alice, Pocket.sats), BigInt.from(31));
    same(balance(view, bob, Pocket.sats), BigInt.from(-31));
    same(view.stayShareByPocket[Pocket.sats]?[bob], BigInt.from(31));
    same(view.timeTravelSummary(null).single.opId, second.opId);
    same(view.explainMemberBalance(bob, Pocket.sats).single.opId, second.opId);
    same(
      GroupProjector.project([root, bill]).expenses.single.lastEditedByMemberId,
      null,
    );
  });

  check('concurrent edits converge by ID and a diamond supersedes both', () {
    final root = genesis();
    final bill = sign(root, expense(amount: BigInt.one));
    final a = sign(root, edit(bill, amount: 11), minute: 999, parents: [bill]);
    final b = sign(root, edit(bill, amount: 12), minute: 1, parents: [bill]);
    final winner = a.opId.compareTo(b.opId) < 0 ? a : b;
    final other = winner == a ? b : a;
    final merge = sign(
      root,
      edit(bill, replaces: other, amount: 33),
      minute: 2,
      parents: [a, b],
    );
    for (final ops in [
      [root, bill, a, b],
      [b, bill, a, root],
      [a, b, root, bill],
    ]) {
      same(
        GroupProjector.project(ops).expenses.single.effectiveOpId,
        winner.opId,
      );
      final view = GroupProjector.project([merge, ...ops]);
      same(view.expenses.single.effectiveOpId, merge.opId);
      same(balance(view, alice, Pocket.sats), BigInt.from(33));
    }
  });

  check(
    'void cuts remove a branch or the entire root, including future edits',
    () {
      final root = genesis();
      final bill = sign(root, expense(amount: BigInt.one));
      final a = sign(root, edit(bill, amount: 11), author: 4, parents: [bill]);
      final b = sign(root, edit(bill, amount: 12), parents: [bill]);
      final descendant = sign(root, edit(bill, replaces: a), parents: [a, b]);
      final cut = sign(
        root,
        OpVoided(targetOpId: a.opId),
        author: 4,
        parents: [descendant],
      );
      final voidRoot = sign(
        root,
        OpVoided(targetOpId: bill.opId),
        author: 4,
        parents: [a],
      );
      final late = sign(root, edit(bill, replaces: b), parents: [b, voidRoot]);
      final ops = [root, bill, a, b, descendant, cut];
      final fallback = GroupProjector.project(ops);
      same(fallback.expenses.single.effectiveOpId, b.opId);
      same(fallback.voidedOpIds.contains(descendant.opId), true);
      same(fallback.voidedOpIds.contains(b.opId), false);
      final deleted = GroupProjector.project([late, voidRoot, ...ops.reversed]);
      same(deleted.expenses.isEmpty, true);
      same(deleted.timeTravelSummary(null).isEmpty, true);
      same(deleted.netBalancesByPocket.isEmpty, true);
      same(
        deleted.voidedOpIds.containsAll([bill.opId, a.opId, b.opId, late.opId]),
        true,
      );
    },
  );

  check(
    'edits require a bound author, a causal parent revision and members',
    () {
      final root = genesis();
      final bill = sign(root, expense(amount: BigInt.one));
      final other = sign(root, expense(amount: BigInt.two));
      final unknownAuthor = sign(root, edit(bill), author: 7, parents: [bill]);
      final wrongLineage = sign(
        root,
        edit(bill, replaces: other),
        parents: [bill, other],
      );
      final nonCausal = sign(root, edit(bill));
      final unknownMember = sign(
        root,
        edit(bill, participant: lucas),
        parents: [bill],
      );
      final view = GroupProjector.project([
        nonCausal,
        bill,
        wrongLineage,
        root,
        unknownAuthor,
        unknownMember,
        other,
      ]);
      same(view.expenses.length, 2);
      same(
        view.expenses.every((row) => row.rootOpId == row.effectiveOpId),
        true,
      );
      same(view.appliedTips.length, 2);
    },
  );

  check(
    'finalizing a superseded fiat revision does not finalize its winner',
    () {
      final root = genesis(policy: AccountingPolicy.satsStandardAtT0);
      final when = DateTime.utc(2026, 1, 2);
      final minute = CoarseHlc.utcMinute(when);
      final bill = sign(
        root,
        expense(amount: BigInt.one, pocket: eur, occurredAtUtcMinute: minute),
      );
      final revised = sign(
        root,
        edit(bill, pocket: eur, occurredAtUtcMinute: minute),
        parents: [bill],
      );
      final oldRate = sign(
        root,
        ExpenseRateFinalized(
          expenseOpId: bill.opId,
          rateSnapshot: rate(observedAt: when),
        ),
        parents: [revised],
      );
      final newRate = sign(
        root,
        ExpenseRateFinalized(
          expenseOpId: revised.opId,
          rateSnapshot: rate(observedAt: when),
        ),
        parents: [oldRate],
      );
      final ops = [root, bill, revised, oldRate];
      final provisional = GroupProjector.project(ops);
      same(provisional.provisionalExpenses.single.opId, revised.opId);
      same(provisional.timeTravelSummary(null).single.t0Rate, null);
      same(provisional.netBalancesByPocket.isEmpty, true);
      final applied = GroupProjector.project([newRate, ...ops.reversed]);
      same(applied.provisionalExpenses.isEmpty, true);
      same(balance(applied, bob, Pocket.sats), BigInt.from(-2500));
    },
  );

  check('legacy cores stay byte-exact; new expense fields are canonical', () {
    final root = genesis();
    final bill = sign(root, expense(amount: BigInt.one));
    final member = sign(
      root,
      MemberUpserted(member: LedgerMemberSpec(id: lucas)),
    );
    final update = sign(
      root,
      edit(
        bill,
        labelCommitmentHex: '11' * 32,
        evidence: CommittedRefEvidence(
          fieldId: CommitmentFieldId.externalRef,
          commitmentHex: '22' * 32,
        ),
      ),
      parents: [bill],
    );
    String core(SignedLedgerOp op) => utf8.decode(op.unsignedCoreBytes);
    SignedLedgerOp decode(SignedLedgerOp op) => LedgerOpCodec.decode(
      op.unsignedCoreBytes,
      declaredOpId: op.opId,
      signatureHex: op.signatureHex,
    );
    same(core(bill).contains('"category"'), false);
    same(core(member).contains('"aliasCommitmentHex"'), false);
    same(
      (decode(bill).payload as ExpenseAdded).category,
      ExpenseCategory.general,
    );
    same((decode(member).payload as MemberUpserted).aliasCommitmentHex, null);
    same(
      (decode(update).payload as ExpenseUpdated).category,
      ExpenseCategory.food,
    );
    same(decode(update).commitments[CommitmentFieldId.label], '11' * 32);
    same(decode(update).commitments[CommitmentFieldId.externalRef], '22' * 32);
    for (final op in [bill, member, update, ...LisbonDemoFixture.load()]) {
      final reencoded = LedgerOpCodec.encodeUnsignedCore(
        groupId: op.payload is GroupCreated ? null : op.groupId,
        causalParents: op.causalParents,
        hlc: op.hlc,
        authorXOnlyPubkeyHex: op.authorXOnlyPubkeyHex,
        payload: decode(op).payload,
      );
      same(utf8.decode(reencoded), core(op));
    }
    for (final (op, mutated) in [
      (
        bill,
        core(bill).replaceFirst('"kind":', '"category":"general","kind":'),
      ),
      (
        member,
        core(member)
            .replaceFirst('"member":', '"aliasCommitmentHex":null,"member":'),
      ),
      (
        update,
        core(update)
            .replaceFirst('"category":"food",', '')
            .replaceFirst('"type":', '"category":"food","type":'),
      ),
    ]) {
      invalid(
        () => LedgerOpCodec.decode(
          Uint8List.fromList(utf8.encode(mutated)),
          declaredOpId: op.opId,
          signatureHex: op.signatureHex,
        ),
      );
    }
  });

  check(
    'bound non-creator adds an open member; alias survives claim and rotation',
    () {
      final root = genesis();
      final open = LedgerMemberSpec(id: lucas);
      final add = sign(
        root,
        MemberUpserted(member: open, aliasCommitmentHex: '11' * 32),
        author: 4,
      );
      final bill = sign(
        root,
        expense(amount: BigInt.one, payer: lucas),
        parents: [add],
      );
      final claim = sign(
        root,
        MemberUpserted(
          member: LedgerMemberSpec(id: lucas, authorXOnlyPubkeyHex: pubkey(5)),
        ),
        author: 5,
        parents: [bill],
      );
      final rotate = sign(
        root,
        MemberUpserted(
          member: LedgerMemberSpec(id: lucas, authorXOnlyPubkeyHex: pubkey(6)),
        ),
        author: 5,
        parents: [claim],
      );
      final view = GroupProjector.project([rotate, claim, add, root, bill]);
      same(view.members[lucas]?.authorXOnlyPubkeyHex, pubkey(6));
      same(view.aliasSourceOpByMember[lucas], add.opId);
      same(add.commitments[CommitmentFieldId.memberAlias], '11' * 32);
      same(view.expenses.single.effectiveOpId, bill.opId);
    },
  );

  check('aliases converge independently of membership keys and weights', () {
    final root = genesis();
    SignedLedgerOp rename(
      String hex, {
      List<SignedLedgerOp>? parents,
      int minute = 101,
      int weight = 1,
    }) => sign(
      root,
      MemberUpserted(
        member: LedgerMemberSpec(
          id: alice,
          authorXOnlyPubkeyHex: pubkey(3),
          defaultWeight: weight,
        ),
        aliasCommitmentHex: hex * 32,
      ),
      author: 4,
      parents: parents,
      minute: minute,
    );
    final a = rename('aa', minute: 200);
    final b = rename('bb', minute: 1);
    final preferred = a.opId.compareTo(b.opId) < 0 ? a : b;
    final latest = rename('cc', parents: [a, b], minute: 2);
    final forgedWeight = rename('dd', parents: [latest], weight: 2);
    final rotate = sign(
      root,
      MemberUpserted(
        member: LedgerMemberSpec(id: alice, authorXOnlyPubkeyHex: pubkey(7)),
      ),
    );
    for (final ops in [
      [a, b, root, rotate],
      [rotate, root, b, a],
    ]) {
      same(
        GroupProjector.project(ops).aliasSourceOpByMember[alice],
        preferred.opId,
      );
      final view = GroupProjector.project([forgedWeight, latest, ...ops]);
      same(view.aliasSourceOpByMember[alice], latest.opId);
      same(view.members[alice]?.authorXOnlyPubkeyHex, pubkey(7));
      same(view.members[alice]?.defaultWeight, 1);
    }
  });

  for (final mode in SplitMode.values) {
    check(
      '$mode preview equals projector with and without fiat conversion',
      () {
        for (final policy in AccountingPolicy.values) {
          final root = genesis(policy: policy);
          final converted = policy == AccountingPolicy.satsStandardAtT0;
          final total = BigInt.parse(converted ? '103' : '9007199254740993');
          final parts = SplitCalculator.compileShares(
            mode: mode,
            totalAmount: total,
            orderedMembers: [bob, alice, lucas],
            included: {alice, bob},
            partsByMember: {alice: 2, bob: 3},
            exactByMember: {alice: BigInt.one, bob: total - BigInt.one},
            basisPointsByMember: {alice: 3333, bob: 6667},
          );
          same(parts.first.memberId, bob);
          final quote = rate(price: '30000');
          final bill = sign(
            root,
            expense(amount: total, pocket: eur, t0: quote, participants: parts),
          );
          final preview = SplitCalculator.previewMemberAmounts(
            allocationScopeId: bill.opId.toHex(),
            totalAmount: total,
            participants: parts,
            expensePocket: eur,
            policy: policy,
            t0Rate: quote,
          );
          final view = GroupProjector.project([root, bill]);
          final pocket = converted ? Pocket.sats : eur;
          same(preview[bob], -balance(view, bob, pocket));
          same(preview[bob], balance(view, alice, pocket));
          for (final id in [alice, bob]) {
            same(preview[id], view.stayShareByPocket[pocket]?[id]);
          }
          same(
            preview.values.fold<BigInt>(BigInt.zero, (a, b) => a + b),
            converted
                ? quote.fiatMinorToSatsExact(total, fiatDecimals: 2)
                : total,
          );
        }
      },
    );
  }

  check(
    'split validation rejects incomplete, invalid and duplicate values',
    () {
      final total = BigInt.from(100);
      final members = [alice, bob];
      same(
        SplitCalculator.remainingToAllocate(
          totalAmount: total,
          exactByMember: {alice: BigInt.from(101)},
        ),
        -BigInt.one,
      );
      void reject(void Function() run) {
        try {
          run();
        } on ArgumentError {
          return;
        }
        throw StateError('Expected invalid split to fail');
      }

      for (final run in <void Function()>[
        () => SplitCalculator.compileShares(
          mode: SplitMode.equal,
          totalAmount: total,
          orderedMembers: [alice, alice],
        ),
        () => SplitCalculator.compileShares(
          mode: SplitMode.equal,
          totalAmount: total,
          orderedMembers: members,
          included: {},
        ),
        () => SplitCalculator.compileShares(
          mode: SplitMode.parts,
          totalAmount: total,
          orderedMembers: members,
          partsByMember: {alice: 0, bob: 1},
        ),
        () => SplitCalculator.compileShares(
          mode: SplitMode.parts,
          totalAmount: total,
          orderedMembers: members,
          partsByMember: {alice: 1},
        ),
        () => SplitCalculator.compileShares(
          mode: SplitMode.exactAmounts,
          totalAmount: total,
          orderedMembers: members,
          exactByMember: {alice: BigInt.one, bob: BigInt.two},
        ),
        () => SplitCalculator.compileShares(
          mode: SplitMode.percentages,
          totalAmount: total,
          orderedMembers: members,
          basisPointsByMember: {alice: 5000, bob: 4999},
        ),
      ]) {
        reject(run);
      }
    },
  );
}
