import 'package:group/group.dart';
import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';
import 'package:sync/sync.dart';
import 'package:test/test.dart';

void main() {
  GroupWorkspace makeWorkspace({
    Duration syncDebounce = const Duration(milliseconds: 500),
    Duration deferredSyncRetry = const Duration(seconds: 15),
    Future<PublishResult> Function(GroupId group, {bool force})?
    synchronizeGroup,
  }) {
    final secrets = InMemorySecretsStore();
    final workspace = GroupWorkspace(
      ledger: MemoryLedgerStore(),
      secrets: secrets,
      keys: BagatelleKeyManager(secrets),
      syncStore: SyncStore.memory(),
      historicalQuote: (_, _) async => null,
      spotQuote: (_) async => null,
      inviteBase: Uri.https('bagatelle.app'),
      syncDebounce: syncDebounce,
      deferredSyncRetry: deferredSyncRetry,
      synchronizeGroup: synchronizeGroup,
    );
    addTearDown(() async {
      await workspace.dispose();
      await workspace.ledger.close();
      await workspace.syncStore.close();
      secrets.close();
    });
    return workspace;
  }

  test(
    'inviteLink exports original genesis charter names, not detachable memberAlias',
    () async {
      final workspace = makeWorkspace();
      final group = await workspace.create(
        title: 'Lisbonne',
        members: [(name: 'Alix', weight: 1), (name: 'Dom', weight: 1)],
        currency: Currency.eur,
        policy: AccountingPolicy.twoPocketFiatPreserved,
      );

      // Rename m0 via detachable memberAlias opening.
      await workspace.renameMember(group, MemberId('m0'), 'Alix Secret Alias');
      final displayed = await workspace.names(group);
      expect(displayed[MemberId('m0')], 'Alix Secret Alias');

      // Invite link must still carry the original genesis charter name.
      final uri = await workspace.inviteLink(group);
      final decoded = InviteFragmentCodec.decode('#${uri.fragment}');
      final m0Charter = decoded.members.singleWhere(
        (m) => m.id == MemberId('m0'),
      );
      expect(m0Charter.localDisplayName, 'Alix');

      // Redacting the alias hides it and invite still only has original charter.
      final projection = await workspace.project(group);
      final aliasOpId = projection.aliasSourceOpByMember[MemberId('m0')]!;
      await workspace.append(
        group,
        EvidenceRedacted(
          targetOpId: aliasOpId,
          fieldId: CommitmentFieldId.memberAlias,
        ),
      );
      final uriAfterRedact = await workspace.inviteLink(group);
      final decodedAfter = InviteFragmentCodec.decode(
        '#${uriAfterRedact.fragment}',
      );
      expect(
        decodedAfter.members
            .singleWhere((m) => m.id == MemberId('m0'))
            .localDisplayName,
        'Alix',
      );
    },
  );

  test(
    'deferred scheduleSync schedules a follow-up retry until published',
    () async {
      var calls = 0;
      final workspace = makeWorkspace(
        syncDebounce: const Duration(milliseconds: 20),
        deferredSyncRetry: const Duration(milliseconds: 40),
        synchronizeGroup: (_, {bool force = false}) async {
          calls++;
          return calls == 1 ? PublishResult.deferred : PublishResult.advertised;
        },
      );
      final group = await workspace.create(
        title: 'SyncTest',
        members: [(name: 'Alix', weight: 1), (name: 'Dom', weight: 1)],
        currency: Currency.eur,
        policy: AccountingPolicy.twoPocketFiatPreserved,
      );
      await workspace.configureRelays(group, [
        Uri.parse('wss://relay.example.com'),
      ]);

      // Wait for initial debounced sync (returns deferred) + follow-up retry (returns published).
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(calls, 2);
    },
  );

  test(
    'ExpensesCubit.save auto-retries transparently on ExpenseFrontierChanged',
    () async {
      final workspace = makeWorkspace();
      final group = await workspace.create(
        title: 'Frontier',
        members: [(name: 'Alix', weight: 1), (name: 'Dom', weight: 1)],
        currency: Currency.eur,
        policy: AccountingPolicy.twoPocketFiatPreserved,
      );
      final projection = await workspace.project(group);
      final cubit = ExpensesCubit(
        workspace,
        group,
        projection: projection,
        policy: AccountingPolicy.twoPocketFiatPreserved,
        fiat: Currency.eur,
        pocket: Pocket.fiat(Currency.eur),
        payer: MemberId('m0'),
        members: projection.members,
      );
      addTearDown(cubit.close);

      cubit.setDigits('25');

      // Advance the group frontier before saving the new expense.
      await workspace.addOpenMember(group, 'Sam');

      final saved = await cubit.save('Dîner');
      expect(saved, isNotNull);
      expect(cubit.state.message, isNull);
    },
  );

  test(
    'SettlementCubit blocks overpayment until confirmed and resets on edit',
    () async {
      final workspace = makeWorkspace();
      final group = await workspace.create(
        title: 'Overpay',
        members: [(name: 'Alix', weight: 1), (name: 'Dom', weight: 1)],
        currency: Currency.eur,
        policy: AccountingPolicy.twoPocketFiatPreserved,
      );
      final cubit = SettlementCubit(workspace, group);
      addTearDown(cubit.close);

      final transfer = SuggestedTransfer(
        debtorId: MemberId('m0'),
        creditorId: MemberId('m1'),
        pocket: Pocket.fiat(Currency.eur),
        amount: BigInt.from(1000),
      );

      // Overpayment without confirmation is blocked.
      expect(await cubit.record(transfer, BigInt.from(1500), null), isFalse);
      expect(cubit.state.overpaymentConfirmed, isFalse);

      // Confirm then reset simulates editing the amount.
      cubit.setOverpaymentConfirmed(true);
      expect(cubit.state.overpaymentConfirmed, isTrue);
      cubit.resetOverpaymentConfirmation();
      expect(cubit.state.overpaymentConfirmed, isFalse);
      expect(await cubit.record(transfer, BigInt.from(1500), null), isFalse);

      // Confirm and record succeeds.
      cubit.setOverpaymentConfirmed(true);
      expect(await cubit.record(transfer, BigInt.from(1500), null), isTrue);
    },
  );

  test('addMember assigns sequential non-colliding low MemberIds', () async {
    final workspace = makeWorkspace();
    final group = await workspace.create(
      title: 'Hues',
      members: [(name: 'Alix', weight: 1), (name: 'Dom', weight: 1)],
      currency: Currency.eur,
      policy: AccountingPolicy.twoPocketFiatPreserved,
    );
    final added1 = await workspace.addOpenMember(group, 'Sam');
    final added2 = await workspace.addOpenMember(group, 'Lou');
    expect(added1, MemberId('m2'));
    expect(added2, MemberId('m3'));
    expect(added1.hueSlot, isNot(added2.hueSlot));
  });
}
