import 'dart:io';
import 'dart:typed_data';

import 'package:group/group.dart';
import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';
import 'package:sync/sync.dart';
import 'package:test/test.dart';

import '../../../packages/sync/test/doubles.dart' show TestRelay, expense;

final _eur = Pocket.fiat(Currency.eur);

final class _Fixture {
  final aRelay = TestRelay('publication-a');
  final bRelay = TestRelay('publication-b');
  final secrets = InMemorySecretsStore();
  DateTime now = DateTime.utc(2026, 12, 28);

  GroupWorkspace open({GroupLedgerStore? journal, SyncStore? sync}) =>
      GroupWorkspace(
        ledger: journal ?? MemoryLedgerStore(),
        secrets: secrets,
        keys: BagatelleKeyManager(secrets),
        syncStore: sync ?? SyncStore.memory(),
        historicalQuote: (_, _) async => null,
        spotQuote: (_) async => null,
        inviteBase: Uri.parse('bagatelle://invite'),
        clock: () => now,
        deferredSyncRetry: const Duration(milliseconds: 200),
        openRelay: (uri) => (uri == aRelay.uri ? aRelay : bRelay).connect(),
      );

  Future<void> close(GroupWorkspace workspace) async {
    await workspace.dispose();
    await workspace.syncStore.close();
    await workspace.ledger.close();
  }

  Future<GroupId> group(GroupWorkspace workspace, TestRelay relay) async {
    final id = await workspace.create(
      title: relay.uri.host,
      members: [(name: 'Alice', weight: 1), (name: 'Bob', weight: 1)],
      currency: Currency.eur,
      policy: AccountingPolicy.twoPocketFiatPreserved,
      bindAllMembers: true,
    );
    await workspace.configureRelays(id, [relay.uri]);
    expect(await workspace.synchronize(id), PublishResult.advertised);
    return id;
  }

  Future<void> accepted(GroupWorkspace workspace, GroupId group) async {
    for (var i = 0; i < 90; i++) {
      if (await workspace.shareState(group) ==
          GroupShareState.noUnsharedLocalWrites) {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    expect(
      await workspace.shareState(group),
      GroupShareState.noUnsharedLocalWrites,
      reason: 'A real manifest ACK should cover the write in A',
    );
  }

  int manifests(TestRelay relay) =>
      relay.accepted.where((event) => event.tag('d') == manifestDTag).length;

  void expectNoDiscovery(TestRelay relay) {
    expect(relay.queries.where((query) => query['limit'] == 1024), isEmpty);
  }

  Future<void> assertRemoteRepayment(
    GroupWorkspace owner,
    GroupId group,
  ) async {
    final memory = MemoryLedgerStore();
    final peerSecrets = InMemorySecretsStore();
    final keys = BagatelleKeyManager(peerSecrets);
    final store = SyncStore.memory();
    final connection = aRelay.connect();
    await InviteFragmentCodec.decode((await owner.inviteLink(group)).fragment)
        .join(memory, keys);
    final key = (await keys.loadGroupSecret(group))!;
    final engine = GroupSyncEngine(
      groupId: group,
      groupSecret32: key,
      ledger: RepositorySyncLedger(memory),
      store: store,
      secretsStore: peerSecrets,
      relays: [connection],
      nowSec: () => now.millisecondsSinceEpoch ~/ 1000,
    );
    key.fillRange(0, key.length, 0);
    try {
      await engine.pull();
      final rows = await memory.readOps(group);
      expect(
        rows.where((row) => row.op.payload is SettlementRecorded),
        hasLength(1),
      );
    } finally {
      await engine.close();
      connection.close();
      await store.close();
      await memory.close();
      peerSecrets.close();
    }
  }
}

void main() {
  late _Fixture fixture;
  setUp(() => fixture = _Fixture());
  tearDown(() => fixture.secrets.close());

  test('a repayment expires in A and is published with B selected', () async {
    final workspace = fixture.open();
    addTearDown(() => fixture.close(workspace));
    final a = await fixture.group(workspace, fixture.aRelay);
    final b = await fixture.group(workspace, fixture.bRelay);
    await workspace.append(
      a,
      ExpenseAdded(
        kind: ExpenseKind.expense,
        pocket: _eur,
        amount: BigInt.from(5000),
        payerId: MemberId('m0'),
        participants: [ExpenseShareSpec(memberId: MemberId('m1'))],
        occurredAtUtcMinute: workspace.nowMinute,
      ),
    );
    fixture.now = fixture.now.add(const Duration(seconds: 16));
    await workspace.synchronize(a);
    final before = fixture.manifests(fixture.aRelay);
    final projection = await workspace.project(a);
    final transfer = workspace.transfers(projection, _eur).single;
    final cubit = SettlementCubit(workspace, a);
    addTearDown(cubit.close);
    workspace.setForegroundSyncGroup(a);
    expect(
      await cubit.record(transfer, transfer.amount, null, pending: true),
      isTrue,
    );
    final draft = workspace.pendingRepayment.active!;
    workspace.setForegroundSyncGroup(b);
    await workspace.activate(b);
    fixture.aRelay.queries.clear();
    fixture.now = fixture.now.add(const Duration(seconds: 16));
    await workspace.pendingRepayment.changes
        .firstWhere((draft) => draft.status == PendingRepaymentStatus.posted)
        .timeout(const Duration(seconds: 12));
    expect(draft.status, PendingRepaymentStatus.posted);
    await fixture.accepted(workspace, a);
    expect(await workspace.lastActiveGroup(), b);
    fixture.expectNoDiscovery(fixture.aRelay);
    expect(fixture.manifests(fixture.aRelay), before + 1);
    await fixture.assertRemoteRepayment(workspace, a);
  });

  test(
    'an expense survives switching before its publication debounce',
    () async {
      final workspace = fixture.open();
      addTearDown(() => fixture.close(workspace));
      final a = await fixture.group(workspace, fixture.aRelay);
      final b = await fixture.group(workspace, fixture.bRelay);
      workspace.setForegroundSyncGroup(a);
      fixture.now = fixture.now.add(const Duration(seconds: 2));
      await workspace.append(a, expense());
      workspace.setForegroundSyncGroup(b);
      final propagation = Stopwatch()..start();
      fixture.aRelay.queries.clear();
      final before = fixture.manifests(fixture.aRelay);
      await fixture.accepted(workspace, a);
      stdout.writeln(
        'Debounce-to-ACK observation: ${propagation.elapsedMilliseconds} ms '
        'within the controlled 15 s poll window',
      );
      fixture.expectNoDiscovery(fixture.aRelay);
      expect(fixture.manifests(fixture.aRelay), before + 1);
      // Neither visible-group changes nor elapsed debounce create another push.
      workspace.setForegroundSyncGroup(b);
      await Future<void>.delayed(const Duration(milliseconds: 650));
      expect(fixture.manifests(fixture.aRelay), before + 1);
    },
  );

  test('retry after relay failure publishes A with B still selected', () async {
    final workspace = fixture.open();
    addTearDown(() => fixture.close(workspace));
    final a = await fixture.group(workspace, fixture.aRelay);
    final b = await fixture.group(workspace, fixture.bRelay);
    workspace.setForegroundSyncGroup(b);
    fixture.aRelay.queries.clear();
    final previous = fixture.aRelay.attempts.length;
    fixture.aRelay.accept = (_) => false;
    fixture.now = fixture.now.add(const Duration(seconds: 2));
    await workspace.append(a, expense());
    await Future<void>.delayed(const Duration(milliseconds: 725));
    expect(fixture.aRelay.attempts.length, previous + 1);
    expect(await workspace.shareState(a), GroupShareState.unsharedLocalWrites);
    fixture.aRelay.accept = (_) => true;
    await Future<void>.delayed(const Duration(milliseconds: 450));
    expect(
      fixture.aRelay.attempts.length,
      previous + 1,
      reason: 'Recovery must not bypass relay backoff',
    );
    fixture.now = fixture.now.add(const Duration(seconds: 30));
    await fixture.accepted(workspace, a);
    fixture.expectNoDiscovery(fixture.aRelay);
  });

  test(
    'restart discovers dirty A in the native stores while opening B',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'publication-visibility-',
      );
      addTearDown(() => dir.delete(recursive: true));
      final keys = BagatelleKeyManager(fixture.secrets);
      final key = Uint8List(32)..[0] = 17;
      addTearDown(() => key.fillRange(0, key.length, 0));
      Future<GroupWorkspace> open() async => fixture.open(
        journal: LedgerRepository(
          await LedgerDatabase.openNative('${dir.path}/journal.sqlite', key),
        ),
        sync: await SyncStore.openNative('${dir.path}/sync.sqlite', keys),
      );
      final first = await open();
      late GroupId a;
      late GroupId b;
      try {
        a = await fixture.group(first, fixture.aRelay);
        b = await fixture.group(first, fixture.bRelay);
        await first.append(a, expense());
        first.setForegroundSyncGroup(b);
        await first.activate(b);
        expect(await first.shareState(a), GroupShareState.unsharedLocalWrites);
      } finally {
        await fixture.close(first);
      }
      final next = await open();
      addTearDown(() => fixture.close(next));
      expect(await next.lastActiveGroup(), b);
      expect(await next.shareState(a), GroupShareState.unsharedLocalWrites);
      final before = fixture.manifests(fixture.aRelay);
      fixture.aRelay.queries.clear();
      fixture.now = fixture.now.add(const Duration(seconds: 20));
      next.setForegroundSyncGroup(b);
      await fixture.accepted(next, a);
      expect(fixture.manifests(fixture.aRelay), before + 1);
      fixture.expectNoDiscovery(fixture.aRelay);
    },
  );
}
