import 'dart:typed_data';

import 'package:bloc_test/bloc_test.dart';
import 'package:group/group.dart';
import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';
import 'package:sync/sync.dart';
import 'package:test/test.dart';

void main() {
  late GroupWorkspace workspace;
  late GroupId group;
  late ExpensesCubit cubit;

  setUp(() async {
    final secrets = InMemorySecretsStore();
    workspace = GroupWorkspace(
      ledger: MemoryLedgerStore(),
      secrets: secrets,
      keys: BagatelleKeyManager(secrets),
      syncStore: SyncStore.memory(),
      historicalQuote: (_, _) async => null,
      spotQuote: (_) async => null,
      inviteBase: Uri.https('bagatelle.app'),
    );
    group = await workspace.create(
      title: 'Test',
      members: [(name: 'Alix', weight: 1), (name: 'Dom', weight: 2)],
      currency: Currency.eur,
      policy: AccountingPolicy.twoPocketFiatPreserved,
    );
    cubit = ExpensesCubit(
      workspace,
      group,
      fiat: Currency.eur,
      pocket: Pocket.fiat(Currency.eur),
      payer: MemberId('m0'),
      members: (await workspace.ledger.project(group)).members,
    );
  });

  tearDown(() async {
    if (!cubit.isClosed) await cubit.close();
    await workspace.dispose();
    await workspace.ledger.close();
    await workspace.syncStore.close();
    workspace.secrets.close();
  });

  blocTest<ExpensesCubit, ExpenseDraft>(
    'advance mode never includes the payer as beneficiary',
    build: () => cubit,
    act: (cubit) => cubit
      ..setKind(ExpenseKind.advance)
      ..setPayer(MemberId('m1')),
    expect: () => [
      isA<ExpenseDraft>().having(
        (state) => state.weights.keys.single,
        'beneficiary',
        MemberId('m1'),
      ),
      isA<ExpenseDraft>().having(
        (state) => state.weights.keys.single,
        'beneficiary',
        MemberId('m0'),
      ),
    ],
  );

  test('offline fiat expense is signed with exact minor units and a salted opening', () async {
    cubit.setDigits('14,05');
    final op = (await cubit.save('Train'))!;
    final expense = op.payload as ExpenseAdded;
    expect(expense.amount, BigInt.from(1405));
    expect(expense.t0Rate, isNull);
    final rows = await workspace.ledger.readOps(group);
    expect(rows.last.openings[CommitmentFieldId.label]!.salt32, hasLength(32));
    expect(rows.last.openings[CommitmentFieldId.label]!.value, 'Train');
    await cubit.voidExpense(op.opId);
    await workspace.ledger.merge([rows.last.entry]);
    final next = await workspace.ledger.readOps(group);
    expect(next[1].openings, isEmpty);
  });

  test(
    'fragment join binds the selected invitee before posting an expense',
    () async {
      final secrets = InMemorySecretsStore();
      final joiner = GroupWorkspace(
        ledger: MemoryLedgerStore(),
        secrets: secrets,
        keys: BagatelleKeyManager(secrets),
        syncStore: SyncStore.memory(),
        historicalQuote: (_, _) async => null,
        spotQuote: (_) async => null,
        inviteBase: Uri.https('bagatelle.app'),
      );
      try {
        final link = await workspace.inviteLink(group);
        expect(await joiner.join('#${link.fragment}'), group);
        final member = MemberId('m1');
        await joiner.claim(group, member);
        final projection = await joiner.ledger.project(group);
        final claim = projection.orderedOps.last;
        expect(claim.payload, isA<MemberUpserted>());
        expect(
          projection.members[member]?.authorXOnlyPubkeyHex,
          await joiner.authorPublicKey(group),
        );
        final bill = await joiner.append(
          group,
          ExpenseAdded(
            kind: ExpenseKind.expense,
            pocket: Pocket.sats,
            amount: BigInt.two,
            payerId: member,
            participants: [ExpenseShareSpec(memberId: MemberId('m0'))],
            occurredAtUtcMinute: joiner.nowMinute,
          ),
        );
        expect(bill.causalParents, contains(claim.opId));
        final book = await joiner.ledger.project(group);
        expect(book.netBalancesByPocket[Pocket.sats]?[member], BigInt.two);
      } finally {
        await joiner.dispose();
        await joiner.ledger.close();
        await joiner.syncStore.close();
        secrets.close();
      }
    },
  );

  test('pasting a BOLT11 in a title does not publish an expense', () async {
    cubit.setDigits('14,05');
    expect(await cubit.save('Invoice: lightning:lnbc25u1qqqqqqqqq'), isNull);
    expect(cubit.state.saving, isFalse);
    expect(cubit.state.message, isNotNull);
    expect(await workspace.ledger.readOps(group), hasLength(1));
  });

  test(
    'a Lightning hash is verified only with a matching disclosed preimage',
    () {
      final preimage = Uint8List(32);
      final hash = Bytes32.sha256(preimage).toHex();
      expect(lightning(hash, DateTime.utc(2026)).hasMatchingPreimage, isFalse);
      expect(
        lightning(
          '$hash ${encodeLowerHex(preimage)}',
          DateTime.utc(2026),
        ).hasMatchingPreimage,
        isTrue,
      );
      preimage[0] = 1;
      expect(
        () =>
            lightning('$hash ${encodeLowerHex(preimage)}', DateTime.utc(2026)),
        throwsFormatException,
      );
    },
  );
}
