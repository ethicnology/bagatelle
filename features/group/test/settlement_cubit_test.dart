import 'dart:typed_data';

import 'package:group/group.dart';
import 'package:kit/kit.dart';
import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';
import 'package:sync/sync.dart';
import 'package:test/test.dart';

final class _FailingReferenceStore extends SecretsStore {
  final _delegate = InMemorySecretsStore();
  int referenceAttempts = 0;

  @override
  bool get isPersistent => false;

  @override
  Future<Uint8List?> read(String key) => _delegate.read(key);

  @override
  Future<void> write(String key, Uint8List value) async {
    if (key.contains('/ref/')) {
      referenceAttempts++;
      throw StateError('Reference storage unavailable');
    }
    await _delegate.write(key, value);
  }

  @override
  Future<bool> writeIfAbsent(String key, Uint8List value) =>
      _delegate.writeIfAbsent(key, value);

  @override
  Future<void> delete(String key) => _delegate.delete(key);

  @override
  void close() => _delegate.close();
}

void main() {
  test('a pending draft blocks requests only for its directional pair, pocket and group', () async {
    final workspace = _openWorkspace();
    final a = await _newGroup(workspace);
    final b = await _newGroup(workspace);
    final nadia = await workspace.addOpenMember(a, 'Nadia');
    final eur = Pocket.fiat(Currency.eur);
    final original = await _owe(workspace, a, eur, BigInt.from(7950));
    final inSats = await _owe(workspace, a, Pocket.sats, BigInt.from(2300));
    final anotherGroup = await _owe(workspace, b, eur, BigInt.from(1500));
    await workspace.append(
      a,
      ExpenseAdded(
        kind: ExpenseKind.expense,
        pocket: eur,
        amount: BigInt.from(1100),
        payerId: original.creditorId,
        participants: [ExpenseShareSpec(memberId: nadia)],
        occurredAtUtcMinute: workspace.nowMinute,
      ),
    );
    final form = SettlementCubit(workspace, a);
    final otherGroup = SettlementCubit(workspace, b);
    addTearDown(form.close);
    addTearDown(otherGroup.close);
    expect(
      await form.record(original, BigInt.from(2000), null, pending: true),
      isTrue,
    );
    final projection = await workspace.project(a);
    final offers = workspace.offeredTransfers(a, projection, eur);
    final partial = offers.singleWhere(
      (item) => item.debtorId == original.debtorId,
    );
    await expectLater(
      form.request(partial),
      throwsA(isA<PendingRepaymentBlocksRequest>()),
    );
    await form.request(offers.singleWhere((item) => item.debtorId == nadia));
    await form.request(inSats);
    await otherGroup.request(anotherGroup);
    expect((await workspace.project(a)).openSettlementRequests, hasLength(2));
    expect((await workspace.project(b)).openSettlementRequests, hasLength(1));
    expect(await workspace.pendingRepayment.flush(), isTrue);
    final id = await form.request(partial);
    final posted = await workspace.project(a);
    expect(posted.settlements.values.single.record.requestId, isNull);
    expect(
      posted.openSettlementRequests[id]!.remainingAmount,
      BigInt.from(5950),
    );
  });

  test('offers match the real projection after each partial repayment without changing posted debt', () async {
    final workspace = _openWorkspace();
    final group = await _newGroup(workspace);
    final pocket = Pocket.fiat(Currency.eur);
    final first = SettlementCubit(workspace, group);
    final second = SettlementCubit(workspace, group);
    addTearDown(first.close);
    addTearDown(second.close);
    final original = await _owe(workspace, group, pocket, BigInt.from(7950));
    expect(
      await first.record(original, BigInt.from(2000), null, pending: true),
      isTrue,
    );
    final posted = await workspace.project(group);
    expect(
      workspace.transfers(posted, pocket).single.amount,
      BigInt.from(7950),
    );
    final reduced = workspace.offeredTransfers(group, posted, pocket).single;
    expect(reduced.amount, BigInt.from(5950));
    expect(
      await second.record(reduced, BigInt.from(1000), null, pending: true),
      isTrue,
    );
    final once = await workspace.project(group);
    expect(once.settlements, hasLength(1));
    expect(workspace.transfers(once, pocket).single.amount, reduced.amount);
    expect(
      workspace.offeredTransfers(group, once, pocket).single.amount,
      BigInt.from(4950),
    );
    expect(await workspace.pendingRepayment.flush(), isTrue);
    final twice = await workspace.project(group);
    expect(twice.settlements, hasLength(2));
    expect(
      workspace.offeredTransfers(group, twice, pocket).single.amount,
      BigInt.from(4950),
    );
  });

  for (final pocket in [Pocket.fiat(Currency.eur), Pocket.sats]) {
    test(
      '$pocket unsigned repayment survives changed debt and requires new consent',
      () async {
        final workspace = _openWorkspace();
        final peer = _openWorkspace();
        final group = await _newGroup(workspace);
        final original = await _owe(
          workspace,
          group,
          pocket,
          BigInt.from(7950),
        );
        await peer.join((await workspace.inviteLink(group)).fragment);
        await peer.claim(group, original.debtorId);
        await peer.ledger.merge(
          (await workspace.ledger.readOps(group)).map((row) => row.entry),
        );
        final cubit = SettlementCubit(workspace, group);
        addTearDown(cubit.close);
        final entered = BigInt.from(6000);
        expect(
          await cubit.record(original, entered, null, pending: true),
          isTrue,
        );
        final draft = workspace.pendingRepayment.active!;
        expect((await workspace.project(group)).settlements, isEmpty);
        await peer.append(
          group,
          SettlementRecorded(
            settlementId: 'd' * 32,
            payerId: original.debtorId,
            payeeId: original.creditorId,
            pocket: pocket,
            amountDischarged: BigInt.from(2000),
          ),
        );
        await workspace.ledger.merge(
          (await peer.ledger.readOps(group)).map((row) => row.entry),
        );
        expect(await workspace.pendingRepayment.flush(), isFalse);
        expect(draft.status, PendingRepaymentStatus.needsReview);
        expect(draft.writeError, isA<SettlementDebtChanged>());
        expect(draft.record.amountDischarged, entered);
        expect(workspace.pendingRepayment.active, same(draft));
        final projection = await workspace.project(group);
        expect(projection.settlements, hasLength(1));
        final fresh = workspace.transfers(projection, pocket).single;
        expect(fresh.amount, BigInt.from(5950));
        final review = SettlementCubit(workspace, group, replacing: draft);
        addTearDown(review.close);
        expect(
          await review.record(
            fresh,
            entered,
            null,
            pending: true,
            replacing: draft,
          ),
          isFalse,
        );
        review.setOverpaymentConfirmed(true);
        expect(
          await review.record(
            fresh,
            entered,
            null,
            pending: true,
            replacing: draft,
          ),
          isTrue,
        );
        final first = workspace.pendingRepayment.flush();
        expect(workspace.pendingRepayment.flush(), same(first));
        expect(await first, isTrue);
        expect(
          (await workspace.project(group)).settlements.values
              .map((item) => item.record.amountDischarged),
          unorderedEquals([BigInt.from(2000), entered]),
        );
      },
    );
  }

  test('second recording flushes the original group; only explicit undo drops the new draft', () async {
    final workspace = _openWorkspace();
    final a = await _newGroup(workspace);
    final b = await _newGroup(workspace);
    final first = SettlementCubit(workspace, a);
    final second = SettlementCubit(workspace, b);
    addTearDown(first.close);
    addTearDown(second.close);
    final amount = BigInt.from(2000);
    final t1 = await _owe(workspace, a, Pocket.sats, amount);
    final t2 = await _owe(workspace, b, Pocket.sats, amount);
    expect(await first.record(t1, amount, null, pending: true), isTrue);
    expect(await second.record(t2, amount, null, pending: true), isTrue);
    expect((await workspace.project(a)).settlements, hasLength(1));
    expect((await workspace.project(b)).settlements, isEmpty);
    final draft = workspace.pendingRepayment.active!;
    expect(draft.group, b);
    expect(workspace.pendingRepayment.undo(draft), isTrue);
    expect(await workspace.pendingRepayment.flush(), isTrue);
    expect((await workspace.project(b)).settlements, isEmpty);
  });

  test(
    'a write failure keeps the unsigned draft and retry writes once',
    () async {
      var failure = false;
      final workspace = _openWorkspace(
        ledger: MemoryLedgerStore(
          persist: (_) async {
            if (failure) throw StateError('Disk unavailable');
          },
        ),
      );
      final group = await _newGroup(workspace);
      final amount = BigInt.from(2000);
      final t = await _owe(workspace, group, Pocket.sats, amount);
      final cubit = SettlementCubit(workspace, group);
      addTearDown(cubit.close);
      expect(await cubit.record(t, amount, null, pending: true), isTrue);
      final draft = workspace.pendingRepayment.active!;
      failure = true;
      expect(await workspace.pendingRepayment.flush(), isFalse);
      expect(draft.status, PendingRepaymentStatus.failed);
      expect((await workspace.project(group)).settlements, isEmpty);
      failure = false;
      final review = SettlementCubit(workspace, group, replacing: draft);
      addTearDown(review.close);
      expect(
        await review.record(t, amount, null, pending: true, replacing: draft),
        isTrue,
      );
      expect(await workspace.pendingRepayment.flush(), isTrue);
      expect((await workspace.project(group)).settlements, hasLength(1));
    },
  );

  test(
    'a remote balance drop invalidates consent to a smaller excess',
    () async {
      GroupWorkspace openWorkspace() {
        final secrets = InMemorySecretsStore();
        final workspace = GroupWorkspace(
          ledger: MemoryLedgerStore(),
          secrets: secrets,
          keys: BagatelleKeyManager(secrets),
          syncStore: SyncStore.memory(),
          historicalQuote: (_, _) async => null,
          spotQuote: (_) async => null,
          inviteBase: Uri.https('bagatelle.app'),
        );
        addTearDown(() async {
          await workspace.dispose();
          await workspace.ledger.close();
          await workspace.syncStore.close();
          secrets.close();
        });
        return workspace;
      }

      final workspace = openWorkspace();
      final peer = openWorkspace();
      final group = await workspace.create(
        title: 'Concurrent settlement',
        members: [(name: 'Alice', weight: 1), (name: 'Bob', weight: 1)],
        currency: Currency.eur,
        policy: AccountingPolicy.twoPocketFiatPreserved,
      );
      final pocket = Pocket.fiat(Currency.eur);
      final transfer = await _owe(workspace, group, pocket, BigInt.from(100));
      final invite = await workspace.inviteLink(group);
      await peer.join(invite.fragment);
      await peer.claim(group, transfer.debtorId);
      await peer.ledger.merge(
        (await workspace.ledger.readOps(group)).map((row) => row.entry),
      );
      final cubit = SettlementCubit(workspace, group);
      addTearDown(cubit.close);
      final entered = BigInt.from(120);
      cubit.setOverpaymentConfirmed(true);

      await peer.append(
        group,
        SettlementRecorded(
          settlementId: 'a' * 32,
          payerId: transfer.debtorId,
          payeeId: transfer.creditorId,
          pocket: pocket,
          amountDischarged: BigInt.from(60),
        ),
      );
      await workspace.ledger.merge(
        (await peer.ledger.readOps(group)).map((row) => row.entry),
      );
      expect(
        workspace
            .transfers(await workspace.project(group), pocket)
            .single
            .amount,
        BigInt.from(40),
      );

      expect(await cubit.record(transfer, entered, null), isFalse);
      expect(cubit.state.suggestedAmount, BigInt.from(40));
      expect(cubit.state.overpaymentConfirmed, isFalse);
      expect((await workspace.project(group)).settlements, hasLength(1));
      expect(await cubit.record(transfer, entered, null), isFalse);
      cubit.setOverpaymentConfirmed(true);
      expect(await cubit.record(transfer, entered, null), isTrue);
      expect((await workspace.project(group)).settlements, hasLength(2));
    },
  );

  test('record keeps the Bitcoin quote selected at submission', () async {
    final secrets = InMemorySecretsStore();
    final rate = demoRate(Currency.eur, DateTime.utc(2026), spot: true);
    final workspace = GroupWorkspace(
      ledger: MemoryLedgerStore(),
      secrets: secrets,
      keys: BagatelleKeyManager(secrets),
      syncStore: SyncStore.memory(),
      historicalQuote: (_, _) async => null,
      spotQuote: (_) async => rate,
      inviteBase: Uri.https('bagatelle.app'),
    );
    addTearDown(() async {
      await workspace.dispose();
      await workspace.ledger.close();
      await workspace.syncStore.close();
      secrets.close();
    });
    final group = await workspace.create(
      title: 'Test',
      members: [(name: 'Alix', weight: 1), (name: 'Dom', weight: 1)],
      currency: Currency.eur,
      policy: AccountingPolicy.twoPocketFiatPreserved,
    );
    final cubit = SettlementCubit(workspace, group);
    addTearDown(cubit.close);
    final pocket = Pocket.fiat(Currency.eur);
    final amount = BigInt.from(100);
    final transfer = await _owe(workspace, group, pocket, amount);
    await cubit.convert(true, pocket);
    final saving = cubit.record(transfer, amount, null);
    await cubit.convert(false, pocket);
    expect(await saving, isTrue);
    final record = (await workspace.ledger.project(group))
        .settlements
        .values
        .single
        .record;
    expect(record.settlementRate?.btcToFiat, rate.btcToFiat);
    expect(record.paidSats, rate.fiatMinorToSatsExact(amount, fiatDecimals: 2));
  });

  test(
    'private-reference write failure does not repost a settlement',
    () async {
      final secrets = _FailingReferenceStore();
      final workspace = GroupWorkspace(
        ledger: MemoryLedgerStore(),
        secrets: secrets,
        keys: BagatelleKeyManager(secrets),
        syncStore: SyncStore.memory(),
        historicalQuote: (_, _) async => null,
        spotQuote: (_) async => null,
        inviteBase: Uri.https('bagatelle.app'),
      );
      addTearDown(() async {
        await workspace.dispose();
        await workspace.ledger.close();
        await workspace.syncStore.close();
        secrets.close();
      });
      final group = await workspace.create(
        title: 'Test',
        members: [(name: 'Alix', weight: 1), (name: 'Dom', weight: 1)],
        currency: Currency.eur,
        policy: AccountingPolicy.twoPocketFiatPreserved,
      );
      final cubit = SettlementCubit(workspace, group);
      addTearDown(cubit.close);
      final amount = BigInt.from(100);
      final transfer = await _owe(workspace, group, Pocket.sats, amount);
      final reference = KitEvidenceInput(
        kind: KitEvidenceKind.onChainReference,
        text: 'a' * 64,
        shareTxid: false,
      );
      final first = await cubit.record(transfer, amount, reference);
      expect((await workspace.ledger.project(group)).settlements, hasLength(1));
      final repeated = await cubit.record(transfer, amount, reference);
      expect((await workspace.ledger.project(group)).settlements, hasLength(1));
      expect(secrets.referenceAttempts, 2);
      expect(first, isTrue);
      expect(repeated, isFalse);
      expect(cubit.state.busy, isFalse);
      expect(cubit.state.recorded, isTrue);
      expect(cubit.state.warning, contains('référence privée'));
    },
  );
}

GroupWorkspace _openWorkspace({MemoryLedgerStore? ledger}) {
  final secrets = InMemorySecretsStore();
  final workspace = GroupWorkspace(
    ledger: ledger ?? MemoryLedgerStore(),
    secrets: secrets,
    keys: BagatelleKeyManager(secrets),
    syncStore: SyncStore.memory(),
    historicalQuote: (_, _) async => null,
    spotQuote: (_) async => null,
    inviteBase: Uri.https('bagatelle.app'),
  );
  addTearDown(() async {
    await workspace.dispose();
    await workspace.ledger.close();
    await workspace.syncStore.close();
    secrets.close();
  });
  return workspace;
}

Future<GroupId> _newGroup(GroupWorkspace workspace) => workspace.create(
  title: 'Test',
  members: [(name: 'Alice', weight: 1), (name: 'Bob', weight: 1)],
  currency: Currency.eur,
  policy: AccountingPolicy.twoPocketFiatPreserved,
);

Future<SuggestedTransfer> _owe(
  GroupWorkspace workspace,
  GroupId group,
  Pocket pocket,
  BigInt amount,
) async {
  await workspace.append(
    group,
    ExpenseAdded(
      kind: ExpenseKind.expense,
      pocket: pocket,
      amount: amount,
      payerId: MemberId('m0'),
      participants: [ExpenseShareSpec(memberId: MemberId('m1'))],
      occurredAtUtcMinute: workspace.nowMinute,
    ),
  );
  return workspace.transfers(await workspace.project(group), pocket).single;
}
