import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:group/group.dart';
import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';
import 'package:sync/sync.dart';
import 'package:test/test.dart';

import '../../../packages/sync/test/doubles.dart' show TestRelay, expense;

void main() {
  final relay = Uri.parse('wss://example.invalid');

  GroupWorkspace workspace({
    List<Uri> relays = const [],
    bool temporary = false,
    MemoryLedgerStore? ledger,
    SyncStore? store,
    SecretsStore? existingSecrets,
    Duration debounce = const Duration(days: 1),
    Future<PublishResult> Function(GroupId, {bool force})? synchronize,
  }) {
    final secrets = existingSecrets ?? InMemorySecretsStore();
    final workspace = GroupWorkspace(
      ledger: ledger ?? MemoryLedgerStore(),
      secrets: secrets,
      keys: BagatelleKeyManager(secrets),
      syncStore: store ?? SyncStore.memory(),
      historicalQuote: (_, _) async => null,
      spotQuote: (_) async => null,
      inviteBase: Uri.https('bagatelle.app'),
      temporary: temporary,
      defaultRelays: relays,
      syncDebounce: debounce,
      synchronizeGroup: synchronize,
    );
    addTearDown(() async {
      await workspace.dispose();
      await workspace.syncStore.close();
      await workspace.ledger.close();
      if (existingSecrets == null) secrets.close();
    });
    return workspace;
  }

  Future<GroupId> create(GroupWorkspace workspace) => workspace.create(
    title: 'Sharing status',
    members: [(name: 'Alice', weight: 1), (name: 'Bob', weight: 1)],
    currency: Currency.eur,
    policy: AccountingPolicy.twoPocketFiatPreserved,
  );

  test('a lost claim can request, receive and claim a new seat', () async {
    final creator = workspace();
    final winner = workspace();
    final guest = workspace();
    final group = await creator.create(
      title: 'Contested seat',
      members: [(name: 'Alice', weight: 1), (name: 'Bob', weight: 1)],
      currency: Currency.eur,
      policy: AccountingPolicy.twoPocketFiatPreserved,
      reserveSlots: true,
    );
    final reserved = MemberId('m1');
    final fragment = (await creator.inviteLink(
      group,
      targetMemberId: reserved,
    )).fragment;
    await winner.join(fragment);
    await guest.join(fragment);
    final oldKey = await guest.memberPublicKey(group, reserved);
    expect(
      await guest.boundMember(group, await guest.project(group)),
      reserved,
    );

    Future<void> replicate(GroupWorkspace source, GroupWorkspace target) async {
      await target.ledger.merge(
        (await source.ledger.readOps(group)).map((row) => row.entry),
      );
    }

    await replicate(winner, creator);
    // The creator witnesses only the winning claim before seeing its rival.
    await creator.renameMember(group, reserved, 'Winner');
    await replicate(guest, creator);
    await replicate(creator, guest);
    expect(await guest.currentMember(group), reserved);
    expect(await guest.boundMember(group, await guest.project(group)), isNull);

    final request = await guest.requestNamedSlot(group, 'Guest');
    await guest.setNamedSlotHandoff(group, request, unconfirmed: true);
    final pending = (await guest.pendingNamedSlot(group))!;
    expect(pending.text == request, isTrue);
    expect(pending.unconfirmed, isTrue);
    expect(pending.member, isNot(reserved));
    final newKey = await guest.memberPublicKey(group, pending.member);
    await creator.authorizeMember(
      group,
      pending.member,
      newKey,
      displayName: 'Guest',
    );
    await replicate(creator, guest);
    expect(await guest.pendingMember(group), pending.member);
    await guest.claim(group, pending.member);
    expect(
      await guest.boundMember(group, await guest.project(group)),
      pending.member,
    );
    expect(await guest.pendingNamedSlot(group), isNull);
    expect(await guest.memberPublicKey(group, reserved), oldKey);
  });

  for (final activityFailure in [false, true]) {
    test(
      'only a reservation failure degrades its group (activity=$activityFailure)',
      () async {
        final secrets = _FailingSecrets();
        addTearDown(secrets.close);
        final original = workspace(existingSecrets: secrets);
        final bad = await create(original);
        final good = await create(original);
        final badKey = 'local-writes/${bad.toHex()}';
        if (activityFailure) {
          secrets.failReadKey = 'workspace.v1/${bad.toHex()}/activeAt';
        }
        final store = SyncStore.memory(
          persist: (values) async {
            if (!activityFailure && values.containsKey(badKey)) {
              throw StateError('Synthetic group reservation failure');
            }
          },
        );
        final loaded = GroupWorkspace(
          ledger: original.ledger,
          secrets: secrets,
          keys: BagatelleKeyManager(secrets),
          syncStore: store,
          historicalQuote: (_, _) async => null,
          spotQuote: (_) async => null,
          inviteBase: Uri.https('bagatelle.app'),
        );
        addTearDown(() async {
          await loaded.dispose();
          await store.close();
        });
        expect(
          (await loaded.listGroups()).map((g) => g.groupId),
          unorderedEquals([bad, good]),
        );
        expect(await loaded.isGroupDegraded(bad), !activityFailure);
        expect(await loaded.isGroupDegraded(good), isFalse);
        if (activityFailure) {
          secrets.failAfterWrite = (
            '/activeAt',
            StateError('Activity write failure'),
          );
          await loaded.activate(bad);
          expect(await loaded.isGroupDegraded(bad), isFalse);
          await loaded.append(bad, expense());
          expect(await loaded.ledger.readOps(bad), hasLength(2));
        } else {
          await expectLater(loaded.append(bad, expense()), throwsStateError);
          expect(await loaded.ledger.readOps(bad), hasLength(1));
        }
        final write = await loaded.append(good, expense());
        expect(
          await store.readUnsharedLocalWrites(loaded.ledger.instanceUuid, good),
          contains(write.opId.toHex()),
        );
      },
    );
  }

  test('native journal and share metadata survive refusal and restart until acceptance', () async {
    final scratch = await Directory.systemTemp.createTemp('bagatelle-share-');
    addTearDown(() => scratch.delete(recursive: true));
    final secrets = InMemorySecretsStore();
    addTearDown(secrets.close);
    final keys = BagatelleKeyManager(secrets);
    final relay = TestRelay('persistent-share')
      ..accept = (event) => event.tag('d') != manifestDTag;
    final storageKey = Uint8List(32)..[31] = 42;
    addTearDown(() => storageKey.fillRange(0, storageKey.length, 0));

    Future<GroupWorkspace> open() async => GroupWorkspace(
      ledger: LedgerRepository(
        await LedgerDatabase.openNative(
          '${scratch.path}/ledger.sqlite',
          storageKey,
        ),
      ),
      syncStore: await SyncStore.openNative(
        '${scratch.path}/sync.sqlite',
        keys,
      ),
      secrets: secrets,
      keys: keys,
      historicalQuote: (_, _) async => null,
      spotQuote: (_) async => null,
      inviteBase: Uri.https('bagatelle.app'),
      defaultRelays: [relay.uri],
      syncDebounce: const Duration(days: 1),
    );
    Future<void> close(GroupWorkspace workspace) async {
      await workspace.dispose();
      await workspace.syncStore.close();
      await workspace.ledger.close();
    }

    Future<PublishResult> publish(
      GroupWorkspace workspace,
      GroupId group,
    ) async {
      final connection = relay.connect();
      final engine = GroupSyncEngine(
        groupId: group,
        groupSecret32: (await keys.loadGroupSecret(group))!,
        ledger: RepositorySyncLedger(workspace.ledger),
        store: workspace.syncStore,
        secretsStore: secrets,
        relays: [connection],
        maxJitterSec: 0,
      );
      try {
        return await engine.publish();
      } finally {
        await engine.close();
        connection.close();
      }
    }

    final first = await open();
    late GroupId group;
    late OpId localWrite;
    try {
      group = await create(first);
      localWrite = (await first.append(group, expense())).opId;
      expect(
        await first.shareState(group),
        GroupShareState.unsharedLocalWrites,
      );
      expect(await publish(first, group), PublishResult.noRelayAccepted);
      expect(
        await first.shareState(group),
        GroupShareState.unsharedLocalWrites,
      );
    } finally {
      await close(first);
    }

    final restarted = await open();
    try {
      expect(
        (await restarted.ledger.readOps(group)).map((row) => row.op.opId),
        contains(localWrite),
      );
      expect(
        await restarted.shareState(group),
        GroupShareState.unsharedLocalWrites,
      );
      relay.accept = (_) => true;
      expect(await publish(restarted, group), PublishResult.advertised);
      expect(
        await restarted.shareState(group),
        GroupShareState.noUnsharedLocalWrites,
      );
    } finally {
      await close(restarted);
    }
    final verified = await open();
    try {
      expect(
        await verified.shareState(group),
        GroupShareState.noUnsharedLocalWrites,
      );
    } finally {
      await close(verified);
    }
  });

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
    expect(
      await guest.shareState(group),
      GroupShareState.noUnsharedLocalWrites,
    );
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

  test(
    'an upgraded or restored ledger without metadata starts unknown',
    () async {
      final creator = workspace(relays: [relay]);
      final group = await create(creator);
      await creator.renameMember(group, MemberId('m0'), 'Offline');
      final snapshot = (creator.ledger as MemoryLedgerStore).snapshot();
      final restored = MemoryLedgerStore.restore(snapshot);
      final upgraded = workspace(
        ledger: restored,
        existingSecrets: creator.secrets,
      );
      expect((await upgraded.shareState(group)).name, 'unknown');

      final differentLedger = MemoryLedgerStore();
      await differentLedger.merge(
        (await restored.readOps(group)).map((row) => row.entry),
      );
      await differentLedger.saveLocalGroup(
        (await restored.readLocalGroup(group))!,
      );
      final fromBackup = workspace(
        ledger: differentLedger,
        existingSecrets: creator.secrets,
      );
      expect((await fromBackup.shareState(group)).name, 'unknown');
    },
  );

  test('a newer ACK does not resolve an uncovered upgrade baseline', () async {
    final creator = workspace(relays: [relay]);
    final group = await create(creator);
    await creator.renameMember(group, MemberId('m0'), 'Before upgrade');
    final restored = MemoryLedgerStore.restore(
      (creator.ledger as MemoryLedgerStore).snapshot(),
    );
    final old = (await restored.readOps(group)).last.op;
    final mock = TestRelay('upgrade');
    final connection = mock.connect();
    final store = SyncStore.memory();
    await store.observeLedger(restored.instanceUuid);
    // The old cursor saw this core (e.g. live) but contains no durable proof.
    await store.writeCursor(group, {
      'remote': [old.opId.toHex()],
    });
    final upgraded = workspace(
      ledger: restored,
      store: store,
      existingSecrets: creator.secrets,
    );
    var now = 100000;
    final engine = GroupSyncEngine(
      groupId: group,
      groupSecret32: (await creator.keys.loadGroupSecret(group))!,
      ledger: RepositorySyncLedger(restored),
      store: store,
      secretsStore: creator.secrets,
      relays: [connection],
      nowSec: () => now,
      maxJitterSec: 0,
    );
    addTearDown(() async {
      await engine.close();
      connection.close();
    });
    expect(await upgraded.shareState(group), GroupShareState.unknown);
    await upgraded.renameMember(group, MemberId('m0'), 'After upgrade');
    expect(
      await upgraded.shareState(group),
      GroupShareState.unsharedLocalWrites,
    );
    expect(await engine.publish(), PublishResult.advertised);
    expect(await upgraded.shareState(group), GroupShareState.unknown);
    expect(
      mock.accepted.where((e) => e.tag('d') == manifestDTag),
      hasLength(1),
    );

    // The existing retention path can publish the previously uncovered core.
    now++;
    expect(await engine.refreshRetention(), PublishResult.advertised);
    expect(
      await upgraded.shareState(group),
      GroupShareState.noUnsharedLocalWrites,
    );
    expect(
      mock.accepted.where((e) => e.tag('d') == manifestDTag),
      hasLength(2),
    );
  });

  test(
    'one failed startup repair does not poison later reads and writes',
    () async {
      final creator = workspace(relays: [relay]);
      final group = await create(creator);
      final failure = StateError('transient sharing metadata failure');
      var attempts = 0;
      SyncStore newStore() => SyncStore.memory(
        persist: (_) async {
          if (++attempts == 1) throw failure;
        },
      );
      GroupWorkspace reopen() => workspace(
        ledger: MemoryLedgerStore.restore(
          (creator.ledger as MemoryLedgerStore).snapshot(),
        ),
        store: newStore(),
        existingSecrets: creator.secrets,
      );
      final degraded = reopen();
      expect((await degraded.listGroups()).single.groupId, group);
      expect(await degraded.isGroupDegraded(group), isTrue);
      await expectLater(
        degraded.renameMember(group, MemberId('m0'), 'Blocked'),
        throwsStateError,
      );
      final reopened = reopen();
      expect((await reopened.listGroups()).single.groupId, group);
      expect(await reopened.isGroupDegraded(group), isFalse);
      expect(await reopened.shareState(group), GroupShareState.unknown);
      await reopened.renameMember(group, MemberId('m0'), 'After retry');
      expect(
        await reopened.shareState(group),
        GroupShareState.unsharedLocalWrites,
      );
      expect(await reopened.ledger.readOps(group), hasLength(2));
    },
  );

  test(
    'a failed origin reservation cannot leave an untracked saved write',
    () async {
      final failure = StateError('origin metadata unavailable');
      var fail = false;
      final store = SyncStore.memory(
        persist: (_) async {
          if (fail) throw failure;
        },
      );
      final local = workspace(relays: [relay], store: store);
      final group = await create(local);
      final root = (await local.ledger.readOps(group)).single.op;
      await store.recordSharedWrites(local.ledger.instanceUuid, group, [
        root.opId.toHex(),
      ]);
      expect(
        await local.shareState(group),
        GroupShareState.noUnsharedLocalWrites,
      );
      fail = true;
      await expectLater(local.append(group, expense()), throwsA(same(failure)));
      expect(await local.ledger.readOps(group), hasLength(1));
      expect(await local.isGroupDegraded(group), isTrue);
      expect(await local.shareState(group), GroupShareState.unknown);
      fail = false;
      await expectLater(local.append(group, expense()), throwsStateError);
      final recovered = local.changes
          .asyncMap(
            (id) async => id == group && !await local.isGroupDegraded(id),
          )
          .firstWhere((ready) => ready);
      local.setPublicationForeground(false);
      local.setPublicationForeground(true);
      await recovered.timeout(const Duration(seconds: 3));
      await local.append(group, expense());
      expect(
        await local.shareState(group),
        GroupShareState.unsharedLocalWrites,
      );
    },
  );

  test('a creation interrupted before its group row stays invisible', () async {
    final failure = StateError('interrupted group creation');
    final secrets = _FailingSecrets()..failBeforeWrite = ('group.v1/', failure);
    addTearDown(secrets.close);
    Map<String, String> persisted = {};
    final store = SyncStore.memory(persist: (next) async => persisted = next);
    final local = workspace(store: store, existingSecrets: secrets);
    await expectLater(create(local), throwsA(same(failure)));
    final key = persisted.keys.singleWhere(
      (key) => key.startsWith('local-writes/'),
    );
    final group = GroupId.fromHex(key.substring('local-writes/'.length));
    final reopened = workspace(
      ledger: MemoryLedgerStore.restore(
        (local.ledger as MemoryLedgerStore).snapshot(),
      ),
      store: SyncStore.memory(initial: persisted),
      existingSecrets: secrets,
    );
    expect(await reopened.listGroups(), isEmpty);
    expect(await reopened.ledger.readOps(group), isEmpty);
    expect(await reopened.shareState(group), GroupShareState.noRelayConfigured);
  });

  test(
    'restart reclaims only origin reservations absent from the journal',
    () async {
      final creator = workspace(relays: [relay]);
      final group = await create(creator);
      final before = (creator.ledger as MemoryLedgerStore).snapshot();
      await creator.renameMember(group, MemberId('m0'), 'Interrupted');
      final pending = await creator.ledger.readOps(group);
      final root = pending.first.op;
      final lost = pending.last.op;
      Map<String, String> metadata = {};
      final originStore = SyncStore.memory(
        persist: (data) async => metadata = data,
      );
      await originStore.recordLocalWrite(creator.ledger.instanceUuid, root);
      await originStore.recordLocalWrite(creator.ledger.instanceUuid, lost);
      await originStore.close();
      final restored = workspace(
        ledger: MemoryLedgerStore.restore(before),
        store: SyncStore.memory(initial: metadata),
        existingSecrets: creator.secrets,
      );

      expect(
        await restored.shareState(group),
        GroupShareState.unsharedLocalWrites,
      );
      expect(
        await restored.syncStore.readUnsharedLocalWrites(
          restored.ledger.instanceUuid,
          group,
        ),
        {root.opId.toHex()},
      );
    },
  );

  test(
    'manifest ACK invalidates while another relay is still waiting',
    () async {
      final slowManifest = Completer<void>();
      final releaseSlow = Completer<void>();
      final slow = TestRelay('slow')
        ..accept = (event) async {
          if (event.tag('d') != manifestDTag) return true;
          slowManifest.complete();
          await releaseSlow.future;
          return false;
        };
      final fast = TestRelay('fast');
      final connections = [
        slow.connect(timeout: const Duration(seconds: 8)),
        fast.connect(),
      ];
      late GroupSyncEngine engine;
      final local = workspace(
        relays: [slow.uri, fast.uri],
        synchronize: (_, {bool force = false}) => engine.publish(),
      );
      final group = await create(local);
      engine = GroupSyncEngine(
        groupId: group,
        groupSecret32: (await local.keys.loadGroupSecret(group))!,
        ledger: RepositorySyncLedger(local.ledger),
        store: local.syncStore,
        secretsStore: local.secrets,
        relays: connections,
      );
      addTearDown(() async {
        await engine.close();
        for (final connection in connections) {
          connection.close();
        }
      });
      final changed = local.changes.first.timeout(const Duration(seconds: 2));
      final publishing = local.synchronize(group);
      try {
        await slowManifest.future;
        expect(await changed, group);
        expect(
          await local.shareState(group),
          GroupShareState.noUnsharedLocalWrites,
        );
      } finally {
        releaseSlow.complete();
        expect(await publishing, PublishResult.advertised);
      }
    },
  );

  test(
    'receipt is observable even if saving the advertised writer fails',
    () async {
      final failure = StateError('writer cleanup failed');
      final cleanupStarted = Completer<void>();
      final releaseCleanup = Completer<void>();
      final store = SyncStore.memory(
        persist: (values) async {
          for (final entry in values.entries) {
            if (!entry.key.startsWith('writer/')) continue;
            if (jsonDecode(entry.value) case {'advertised': final Object _}) {
              cleanupStarted.complete();
              await releaseCleanup.future;
              throw failure;
            }
          }
        },
      );
      final mock = TestRelay('cleanup');
      final connection = mock.connect();
      final local = workspace(relays: [mock.uri], store: store);
      final group = await create(local);
      final engine = GroupSyncEngine(
        groupId: group,
        groupSecret32: (await local.keys.loadGroupSecret(group))!,
        ledger: RepositorySyncLedger(local.ledger),
        store: store,
        secretsStore: local.secrets,
        relays: [connection],
      );
      addTearDown(() async {
        await engine.close();
        connection.close();
      });
      final changed = local.changes.first.timeout(const Duration(seconds: 2));
      final failed = expectLater(engine.publish(), throwsA(same(failure)));
      try {
        await cleanupStarted.future;
        expect(await changed, group);
      } finally {
        releaseCleanup.complete();
        await failed;
      }
      expect(
        await local.shareState(group),
        GroupShareState.noUnsharedLocalWrites,
      );
    },
  );

  for (final joining in [false, true]) {
    for (final stage in [
      'relay write',
      'relay acknowledgment',
      'origin',
      'genesis',
      'group row',
    ]) {
      test(
        '${joining ? 'join' : 'creation'} is retryable after $stage failure',
        () async {
          final creator = joining ? workspace(relays: [relay]) : null;
          final invited = creator == null ? null : await create(creator);
          final invite = invited == null
              ? null
              : (await creator!.inviteLink(invited)).fragment;
          final failure = StateError('Injected $stage failure');
          final secrets = _FailingSecrets()
            ..failBeforeRelay = stage == 'relay write' ? failure : null
            ..failAfterWrite = stage == 'relay acknowledgment'
                ? ('/relays', failure)
                : null;
          addTearDown(secrets.close);
          var injecting = true;
          final store = SyncStore.memory(
            persist: (values) async {
              if (injecting &&
                  stage == 'origin' &&
                  values.keys.any((key) => key.startsWith('local-writes/'))) {
                throw failure;
              }
            },
          );
          final ledger = MemoryLedgerStore(
            persist: (snapshot) async {
              final data = jsonDecode(snapshot) as List<Object?>;
              final groups = data[2]! as List<Object?>;
              final ops = data[3]! as List<Object?>;
              if (injecting &&
                  ((stage == 'genesis' && ops.isNotEmpty) ||
                      (stage == 'group row' && groups.isNotEmpty))) {
                throw failure;
              }
              if (ops.isNotEmpty) {
                expect(groups, hasLength(1), reason: 'No genesis-only commit');
                final groupRow = groups.single as List<Object?>;
                expect(
                  await secrets.read('workspace.v1/${groupRow.first}/relays'),
                  isNotNull,
                  reason:
                      'Relays must already be stored before the ledger commit',
                );
              }
            },
          );
          final local = workspace(
            relays: [relay],
            ledger: ledger,
            store: store,
            existingSecrets: secrets,
          );
          Future<GroupId> run() =>
              invite == null ? create(local) : local.join(invite);
          final before = ledger.snapshot();
          await expectLater(run(), throwsA(same(failure)));
          expect(ledger.snapshot(), before);
          expect(await local.listGroups(), isEmpty);
          final written = secrets.relayWriteKey;
          if (stage == 'relay acknowledgment' ||
              stage == 'genesis' ||
              stage == 'group row') {
            expect(written, isNotNull);
            expect(await secrets.read(written!), isNotNull);
          }

          injecting = false;
          secrets.failBeforeRelay = null;
          secrets.failAfterWrite = null;
          final retried = await run();
          if (invited != null) expect(retried, invited);
          expect(await local.relays(retried), [relay]);
          expect(await local.ledger.readOps(retried), hasLength(1));
          expect((await local.listGroups()).single.groupId, retried);
        },
      );
    }
  }

  test('joining retries a rejected relay list rather than adopting it', () async {
    final creator = workspace(relays: [relay]);
    final group = await create(creator);
    final link = await creator.inviteLink(group);
    final secrets = _FailingSecrets()..substituteRelayWrite = true;
    addTearDown(secrets.close);
    final guest = workspace(existingSecrets: secrets);
    await expectLater(guest.join(link.fragment), throwsStateError);
    expect(await guest.ledger.readOps(group), isEmpty);
    expect(await guest.ledger.readLocalGroup(group), isNull);
    secrets.substituteRelayWrite = false;
    expect(await guest.join(link.fragment), group);
    expect(await guest.relays(group), [relay]);
    expect(await guest.ledger.readOps(group), hasLength(1));
  });

  test(
    'failed post-append claim metadata still notifies and schedules',
    () async {
      final creator = workspace(relays: [relay]);
      final group = await create(creator);
      final secrets = _FailingSecrets();
      addTearDown(secrets.close);
      final joined = Completer<void>();
      final claimed = Completer<void>();
      final guest = workspace(
        existingSecrets: secrets,
        debounce: Duration.zero,
        synchronize: (_, {bool force = false}) async {
          (joined.isCompleted ? claimed : joined).complete();
          return PublishResult.unchanged;
        },
      );
      await guest.join((await creator.inviteLink(group)).fragment);
      await joined.future;
      final failure = StateError('claim metadata failed');
      secrets.failAfterWrite = ('/me', failure);
      final changed = guest.changes.first.timeout(const Duration(seconds: 2));
      await expectLater(
        guest.claim(group, MemberId('m1')),
        throwsA(same(failure)),
      );
      expect(await guest.ledger.readOps(group), hasLength(2));
      expect(await changed, group);
      await claimed.future.timeout(const Duration(seconds: 2));
    },
  );

  test('joining and claiming share one debounced post-claim sync', () async {
    final creator = workspace(relays: [relay]);
    final group = await creator.create(
      title: 'Reserved seat',
      members: [(name: 'Alice', weight: 1), (name: 'Bob', weight: 1)],
      currency: Currency.eur,
      policy: AccountingPolicy.twoPocketFiatPreserved,
      reserveSlots: true,
    );
    final postClaim = Completer<void>();
    const debounce = Duration(milliseconds: 40);
    var calls = 0;
    final guest = workspace(
      debounce: debounce,
      synchronize: (group, {bool force = false}) async {
        if (++calls == 2) postClaim.complete();
        return PublishResult.unchanged;
      },
    );
    final link = await creator.inviteLink(
      group,
      targetMemberId: MemberId('m1'),
    );
    await guest.join(link.fragment);
    expect(calls, 1); // Pre-claim lookup.
    await postClaim.future.timeout(const Duration(seconds: 2));
    await Future<void>.delayed(debounce * 3);
    expect(calls, 2);
  });
}

final class _FailingSecrets extends SecretsStore {
  final _store = InMemorySecretsStore();
  (String, StateError)? failBeforeWrite;
  (String, StateError)? failAfterWrite;
  StateError? failBeforeRelay;
  String? relayWriteKey;
  bool substituteRelayWrite = false;
  String? failReadKey;

  @override
  bool get isPersistent => false;

  @override
  Future<Uint8List?> read(String key) async {
    if (key == failReadKey) throw StateError('Synthetic activity read failure');
    return _store.read(key);
  }

  @override
  Future<void> write(String key, Uint8List value) async {
    if (key.endsWith('/relays')) {
      relayWriteKey = key;
      if (failBeforeRelay case final failure?) throw failure;
      if (substituteRelayWrite) value = utf8.encode('[]');
    }
    if (failBeforeWrite case (final prefix, final failure)
        when key.startsWith(prefix)) {
      throw failure;
    }
    await _store.write(key, value);
    if (failAfterWrite case (final suffix, final failure)
        when key.endsWith(suffix)) {
      throw failure;
    }
  }

  @override
  Future<bool> writeIfAbsent(String key, Uint8List value) =>
      _store.writeIfAbsent(key, value);

  @override
  Future<void> delete(String key) => _store.delete(key);

  @override
  void close() => _store.close();
}
