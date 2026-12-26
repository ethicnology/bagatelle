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
