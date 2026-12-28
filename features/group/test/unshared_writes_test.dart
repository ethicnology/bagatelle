import 'package:group/group.dart';
import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';
import 'package:sync/sync.dart';
import 'package:test/test.dart';

void main() {
  final relay = Uri.parse('wss://example.invalid');

  GroupWorkspace workspace({
    List<Uri> relays = const [],
    bool temporary = false,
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
      temporary: temporary,
      defaultRelays: relays,
      syncDebounce: const Duration(days: 1),
    );
    addTearDown(() async {
      await workspace.dispose();
      await workspace.syncStore.close();
      await workspace.ledger.close();
      secrets.close();
    });
    return workspace;
  }

  Future<GroupId> create(GroupWorkspace workspace) => workspace.create(
    title: 'Sharing status',
    members: [(name: 'Alice', weight: 1), (name: 'Bob', weight: 1)],
    currency: Currency.eur,
    policy: AccountingPolicy.twoPocketFiatPreserved,
  );

  test(
    'activation, invite genesis and received operations do not count',
    () async {
      final creator = workspace(relays: [relay]);
      final group = await create(creator);
      expect(
        await creator.shareState(group),
        GroupShareState.unsharedLocalWrites,
      );
      final guest = workspace();
      await guest.join((await creator.inviteLink(group)).fragment);
      await guest.activate(group);
      await guest.project(group);
      expect(
        await guest.shareState(group),
        GroupShareState.noUnsharedLocalWrites,
      );

      await creator.renameMember(group, MemberId('m0'), 'Alix');
      await guest.ledger.merge(
        (await creator.ledger.readOps(group)).map((row) => row.entry),
      );
      expect(
        await guest.shareState(group),
        GroupShareState.noUnsharedLocalWrites,
      );
      final changed = guest.changes.first;
      await guest.claim(group, MemberId('m1'));
      expect(await changed, group);
      expect(
        await guest.shareState(group),
        GroupShareState.unsharedLocalWrites,
      );
    },
  );

  test('an interrupted origin reservation is not a saved write', () async {
    final creator = workspace(relays: [relay]);
    final group = await create(creator);
    await creator.renameMember(group, MemberId('m0'), 'Alix');
    final op = (await creator.ledger.readOps(group)).last.op;
    final guest = workspace();
    await guest.join((await creator.inviteLink(group)).fragment);
    await guest.syncStore.recordLocalWrite(guest.ledger.instanceUuid, op);
    expect(await guest.shareState(group), GroupShareState.noUnsharedLocalWrites);
  });

  test('no relay and temporary sessions are distinct from unshared', () async {
    final local = workspace();
    final group = await create(local);
    expect(await local.shareState(group), GroupShareState.noRelayConfigured);
    await local.configureRelays(group, [relay]);
    expect(await local.shareState(group), GroupShareState.unsharedLocalWrites);
    await local.configureRelays(group, []);
    expect(await local.shareState(group), GroupShareState.noRelayConfigured);
    final temporary = workspace(relays: [relay], temporary: true);
    expect(
      await temporary.shareState(await create(temporary)),
      GroupShareState.temporarySession,
    );
  });
}
