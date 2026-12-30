import 'dart:async';

import 'package:ledger/ledger.dart';
import 'package:sync/sync.dart';
import 'package:test/test.dart';

import 'doubles.dart';

void main() {
  test('restart resumes chunk checkpoints before any manifest ACK', () async {
    final root = genesis();
    final group = root.groupId;
    final secrets = PersistentTestSecrets();
    final relay = TestRelay('chunk-checkpoint');
    final connection = relay.connect(timeout: const Duration(seconds: 10));
    final ledger = MemoryLedgerStore();
    await ledger.merge([
      LedgerOpEntry(root),
      for (var i = 1; i <= 90; i++)
        LedgerOpEntry(sign(root, expense(amount: i))),
    ]);
    Map<String, String> persisted = {};
    SyncStore makeStore(Map<String, String> initial) => SyncStore.memory(
      initial: initial,
      persist: (next) async => persisted = next,
    );
    var store = makeStore(persisted);
    GroupSyncEngine makeEngine() => GroupSyncEngine(
      groupId: group,
      groupSecret32: seed,
      ledger: RepositorySyncLedger(ledger),
      store: store,
      secretsStore: secrets,
      relays: [connection],
      nowSec: () => 100000,
      maxJitterSec: 0,
    );
    var engine = makeEngine();
    final reached = Completer<void>();
    final allow = Completer<bool>();
    addTearDown(() async {
      if (!allow.isCompleted) allow.complete(false);
      await engine.close();
      connection.close();
      await store.close();
      await ledger.close();
      secrets.close();
    });
    var chunks = 0;
    relay.accept = (event) {
      expect(event.tag('d'), isNot(manifestDTag));
      if (++chunks == 2) {
        reached.complete();
        return allow.future;
      }
      return true;
    };
    final publication = engine.publish();
    await reached.future.timeout(const Duration(seconds: 40));
    final onRestart = Map<String, String>.of(persisted);
    final accepted = relay.accepted.map((event) => event.id).toSet();
    expect(accepted, hasLength(1));
    allow.complete(false);
    expect(await publication, PublishResult.noRelayAccepted);

    await engine.close();
    await store.close();
    store = makeStore(onRestart);
    engine = makeEngine();
    relay.attempts.clear();
    relay.accept = (_) => true;
    expect(await engine.publish(), PublishResult.advertised);
    expect(
      relay.attempts.map((event) => event.id).toSet().intersection(accepted),
      isEmpty,
    );
    expect(relay.attempts.last.tag('d'), manifestDTag);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('restart recovers an authenticated manifest after receipt persistence failed', () async {
    final root = genesis();
    final group = root.groupId;
    final secrets = PersistentTestSecrets();
    final relay = TestRelay('receipt-loss');
    final connection = relay.connect();
    final ledger = MemoryLedgerStore();
    await ledger.append(root);
    Map<String, String> persisted = {};
    var failReceipt = false;
    final failure = StateError('interrupted receipt commit');
    SyncStore makeStore() => SyncStore.memory(
      initial: persisted,
      persist: (next) async {
        final key = 'local-writes/${group.toHex()}';
        if (failReceipt && persisted[key] != next[key]) throw failure;
        persisted = next;
      },
    );
    var store = makeStore();
    GroupSyncEngine makeEngine() => GroupSyncEngine(
      groupId: group,
      groupSecret32: seed,
      ledger: RepositorySyncLedger(ledger),
      store: store,
      secretsStore: secrets,
      relays: [connection],
      nowSec: () => 100000,
      maxJitterSec: 0,
    );
    var engine = makeEngine();
    addTearDown(() async {
      await engine.close();
      connection.close();
      await store.close();
      await ledger.close();
      secrets.close();
    });
    await store.recordLocalWrite(ledger.instanceUuid, root);
    failReceipt = true;
    await expectLater(engine.publish(), throwsA(same(failure)));
    expect(
      relay.accepted.where((e) => e.tag('d') == manifestDTag),
      hasLength(1),
    );
    await engine.close();
    await store.close();
    failReceipt = false;
    relay.accept = (_) => false;
    store = makeStore();
    engine = makeEngine();
    expect(await store.readUnsharedLocalWrites(ledger.instanceUuid, group), {
      root.opId.toHex(),
    });
    await engine.publish();
    expect(
      await store.readUnsharedLocalWrites(ledger.instanceUuid, group),
      isEmpty,
    );
  });

  test(
    'a failed receipt is saved before a newer refused publication',
    () async {
      final root = genesis();
      final later = sign(root, expense());
      final group = root.groupId;
      final secrets = PersistentTestSecrets();
      final relay = TestRelay('receipt-before-replacement');
      final connection = relay.connect();
      final ledger = MemoryLedgerStore();
      final failure = StateError('interrupted receipt commit');
      var failReceipt = false;
      final store = SyncStore.memory(
        persist: (_) async {
          if (failReceipt &&
              relay.accepted.any((e) => e.tag('d') == manifestDTag)) {
            throw failure;
          }
        },
      );
      var now = 100000;
      final engine = GroupSyncEngine(
        groupId: group,
        groupSecret32: seed,
        ledger: RepositorySyncLedger(ledger),
        store: store,
        secretsStore: secrets,
        relays: [connection],
        nowSec: () => now,
        maxJitterSec: 0,
      );
      addTearDown(() async {
        await engine.close();
        connection.close();
        await store.close();
        await ledger.close();
        secrets.close();
      });
      await store.recordLocalWrite(ledger.instanceUuid, root);
      await ledger.append(root);
      failReceipt = true;
      await expectLater(engine.publish(), throwsA(same(failure)));
      final accepted = relay.accepted.singleWhere(
        (event) => event.tag('d') == manifestDTag,
      );
      failReceipt = false;
      relay.accept = (event) => event.tag('d') != manifestDTag;
      await store.recordLocalWrite(ledger.instanceUuid, later);
      await ledger.append(later);
      final queries = relay.queries.length;
      now++;
      expect(await engine.publish(), PublishResult.noRelayAccepted);
      expect(await store.readUnsharedLocalWrites(ledger.instanceUuid, group), {
        later.opId.toHex(),
      });
      expect(relay.queries, hasLength(queries));
      expect(
        relay.attempts.where(
          (event) => event.tag('d') == manifestDTag && event.id != accepted.id,
        ),
        hasLength(1),
      );
      now++;
      expect(await engine.publish(), PublishResult.noRelayAccepted);
      expect(await store.readUnsharedLocalWrites(ledger.instanceUuid, group), {
        later.opId.toHex(),
      });
    },
  );

  test(
    'an authenticated peer bundle retires only the operations it contains',
    () async {
      final root = genesis();
      final later = sign(root, expense());
      final otherLocal = sign(root, expense(amount: 2));
      final group = root.groupId;
      final relay = TestRelay('peer-proof');
      final peerLedger = MemoryLedgerStore();
      final localLedger = MemoryLedgerStore();
      final peerStore = SyncStore.memory();
      final localStore = SyncStore.memory();
      final peerSecrets = PersistentTestSecrets();
      final localSecrets = PersistentTestSecrets();
      final peerConnection = relay.connect();
      final localConnection = relay.connect();
      GroupSyncEngine engine(
        MemoryLedgerStore ledger,
        SyncStore store,
        PersistentTestSecrets secrets,
        RelayConnection connection,
      ) => GroupSyncEngine(
        groupId: group,
        groupSecret32: seed,
        ledger: RepositorySyncLedger(ledger),
        store: store,
        secretsStore: secrets,
        relays: [connection],
        nowSec: () => 100000,
      );
      final peer = engine(peerLedger, peerStore, peerSecrets, peerConnection);
      final local = engine(
        localLedger,
        localStore,
        localSecrets,
        localConnection,
      );
      addTearDown(() async {
        await Future.wait([peer.close(), local.close()]);
        peerConnection.close();
        localConnection.close();
        await Future.wait([
          peerStore.close(),
          localStore.close(),
          peerLedger.close(),
          localLedger.close(),
        ]);
        peerSecrets.close();
        localSecrets.close();
      });
      await peerLedger.merge([LedgerOpEntry(root), LedgerOpEntry(later)]);
      await localLedger.merge([
        LedgerOpEntry(root),
        LedgerOpEntry(later),
        LedgerOpEntry(otherLocal),
      ]);
      for (final op in [later, otherLocal]) {
        await localStore.recordLocalWrite(localLedger.instanceUuid, op);
      }
      expect(await peer.publish(), PublishResult.advertised);
      relay.accept = (_) => false;
      await local.pull();
      expect(
        await localStore.readUnsharedLocalWrites(
          localLedger.instanceUuid,
          group,
        ),
        {otherLocal.opId.toHex()},
      );
    },
  );

  test(
    'only an accepted manifest clears its locally written operations',
    () async {
      final root = genesis();
      final group = root.groupId;
      final secrets = PersistentTestSecrets();
      final first = TestRelay('first');
      final second = TestRelay('second')..accept = (_) => false;
      final acceptStarted = Completer<void>();
      final allowAcceptance = Completer<void>();
      var pause = false;
      first.accept = (event) async {
        if (event.tag('d') != manifestDTag) return true;
        if (!pause) return false;
        pause = false;
        acceptStarted.complete();
        await allowAcceptance.future;
        return true;
      };

      Map<String, String> persisted = {};
      String? journal;
      var ledger = MemoryLedgerStore(persist: (value) async => journal = value);
      SyncStore makeStore() => SyncStore.memory(
        initial: persisted,
        persist: (value) async => persisted = value,
      );
      var store = makeStore();
      var now = 100000;
      final connections = [first.connect(), second.connect()];
      GroupSyncEngine makeEngine() => GroupSyncEngine(
        groupId: group,
        groupSecret32: seed,
        ledger: RepositorySyncLedger(ledger),
        store: store,
        secretsStore: secrets,
        relays: connections,
        nowSec: () => now,
        maxJitterSec: 0,
      );
      var engine = makeEngine();
      addTearDown(() async {
        if (!allowAcceptance.isCompleted) allowAcceptance.complete();
        await engine.close();
        for (final connection in connections) {
          connection.close();
        }
        await store.close();
        await ledger.close();
        secrets.close();
      });

      Future<void> write(SignedLedgerOp op) async {
        await store.recordLocalWrite(ledger.instanceUuid, op);
        await ledger.append(op);
      }

      Future<Set<String>> pending() =>
          store.readUnsharedLocalWrites(ledger.instanceUuid, group);

      expect(await pending(), isEmpty);
      await write(root);
      expect(await pending(), {root.opId.toHex()});
      await engine.broadcastLive(root);
      expect(await pending(), {root.opId.toHex()});
      expect(await engine.synchronize(), PublishResult.noRelayAccepted);
      expect(await pending(), {root.opId.toHex()});
      expect(await engine.synchronize(), PublishResult.deferred);
      expect(await pending(), {root.opId.toHex()});
      now += 30;
      expect(await engine.synchronize(), PublishResult.noRelayAccepted);
      expect(await pending(), {root.opId.toHex()});

      // Reopen both stores with the original ledger UUID and outstanding write.
      await engine.close();
      await ledger.close();
      await store.close();
      ledger = MemoryLedgerStore.restore(
        journal!,
        persist: (value) async => journal = value,
      );
      store = makeStore();
      engine = makeEngine();
      expect(await pending(), {root.opId.toHex()});

      pause = true;
      final publication = engine.publish();
      await acceptStarted.future;
      final later = sign(root, expense());
      final concurrent = sign(root, expense(amount: 200));
      await Future.wait([write(later), write(concurrent)]);
      final voided = sign(
        root,
        OpVoided(targetOpId: later.opId),
        minute: 102,
        parents: [later],
      );
      await write(voided);
      final laterIds = {
        for (final op in [later, concurrent, voided]) op.opId.toHex(),
      };
      expect(await pending(), {root.opId.toHex(), ...laterIds});
      final queuedPublication = engine.publish();
      allowAcceptance.complete();
      expect(await publication, PublishResult.advertised);
      expect(await pending(), laterIds);

      // The clock advanced during the refusal window, so this new snapshot
      // can publish immediately, but both relays still refuse its manifest.
      expect(await queuedPublication, PublishResult.noRelayAccepted);
      expect(await pending(), laterIds);
      now++;
      first.accept = (_) => true;
      expect(await engine.publish(), PublishResult.advertised);
      expect(await pending(), isEmpty);
      final advertised = first.accepted
          .where((event) => event.tag('d') == manifestDTag)
          .toList();
      expect(advertised, hasLength(2));
      expect(advertised.last.id, isNot(advertised.first.id));

      await engine.close();
      await store.close();
      store = makeStore();
      engine = makeEngine();
      expect(await pending(), isEmpty);
    },
  );
}
