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
      final transfer = SuggestedTransfer(
        debtorId: MemberId('m0'),
        creditorId: MemberId('m1'),
        pocket: Pocket.sats,
        amount: amount,
      );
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
      expect(cubit.state.status, contains('référence privée'));
    },
  );
}
