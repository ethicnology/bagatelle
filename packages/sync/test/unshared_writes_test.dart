import 'dart:async';

import 'package:ledger/ledger.dart';
import 'package:sync/sync.dart';
import 'package:test/test.dart';

import 'doubles.dart';

void main() {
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
      await write(later);
      expect(await pending(), {root.opId.toHex(), later.opId.toHex()});
      allowAcceptance.complete();
      expect(await publication, PublishResult.advertised);
      expect(await pending(), {later.opId.toHex()});

      expect(await engine.publish(), PublishResult.deferred);
      expect(await pending(), {later.opId.toHex()});
      now++;
      first.accept = (_) => true;
      expect(await engine.publish(), PublishResult.advertised);
      expect(await pending(), isEmpty);

      await engine.close();
      await store.close();
      store = makeStore();
      engine = makeEngine();
      expect(await pending(), isEmpty);
    },
  );
}
