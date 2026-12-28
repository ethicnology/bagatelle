import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:sync/sync.dart';
import 'package:test/test.dart';

import 'doubles.dart';

void main() {
  test(
    'partial manifests skip already merged chunks after SQLite reopen',
    () async {
      final dir = await _scratch();
      addTearDown(() => dir.delete(recursive: true));
      final root = genesis();
      final journal = MemoryLedgerStore();
      addTearDown(journal.close);
      final secrets = InMemorySecretsStore();
      addTearDown(secrets.close);
      final keys = BagatelleKeyManager(secrets);
      final relay = TestRelay('partial');
      final connection = relay.connect();
      addTearDown(connection.close);
      final writer = await keys.getOrCreateOuterNostrKeypair(
        GroupId.hash([42]),
      );
      final pub = encodeLowerHex(writer.xOnlyPubkey32);
      final discovery = encodeLowerHex(
        await keys.computeDiscoveryTag(seed, utf8.encode(discoveryTagMessage)),
      );
      final codec = EnvelopeCodec(seed);
      final refs = <ChunkRef>[];
      final chunks = <NostrNip01Event>[];
      NostrNip01Event event(String tag, Uint8List envelope) =>
          NostrNip01Event.sign(
            keypair: writer,
            createdAt: 1798171200,
            kind: historyKind,
            tags: [
              ['d', tag],
              ['t', discovery],
            ],
            content: base64Encode(envelope),
          );
      for (final op in [root, sign(root, expense())]) {
        final wire = LedgerWireCodec.splitChunks([LedgerOpEntry(op)]).single;
        final chunk = await codec.sealChunk(wire.bytes, outerPubkeyHex: pub);
        refs.add(
          ChunkRef(
            chunkDTag: chunk.dTag,
            fullEnvelopeSha256Hex: chunk.envelopeSha256Hex,
            opIdsCount: wire.opIdsCount,
          ),
        );
        chunks.add(event(chunk.dTag, chunk.envelope));
      }

      Future<void> manifest(int seq) async {
        final sealed = await codec.sealManifest(
          SyncManifest(groupId: root.groupId, chunks: refs).encode(),
          outerPubkeyHex: pub,
          manifestSeq: seq,
        );
        final signed = event(manifestDTag, sealed);
        relay.events[signed.id] = signed;
      }

      Future<void> pull() async {
        final store = await SyncStore.openNative(
          '${dir.path}/sync.sqlite',
          keys,
        );
        final engine = GroupSyncEngine(
          groupId: root.groupId,
          groupSecret32: seed,
          ledger: RepositorySyncLedger(journal),
          store: store,
          secretsStore: secrets,
          relays: [connection],
        );
        try {
          await engine.pull();
        } finally {
          await engine.close();
          await store.close();
        }
      }

      await manifest(1);
      relay.events[chunks.first.id] = chunks.first;
      await pull();
      expect(await journal.readOps(root.groupId), hasLength(1));
      relay.events
        ..remove(chunks.first.id)
        ..[chunks.last.id] = chunks.last;
      relay.queries.clear();
      await manifest(2);
      await pull();
      expect(await journal.readOps(root.groupId), hasLength(2));
      expect(relay.queries.map((q) => [q['#d'], q['authors']]), [
        [
          [manifestDTag],
          null,
        ],
        [
          [manifestDTag],
          [pub],
        ],
        [
          [refs.last.chunkDTag],
          [pub],
        ],
      ]);
      relay.queries.clear();
      await manifest(3);
      await pull();
      expect(relay.queries.map((q) => [q['#d'], q['authors']]), [
        [
          [manifestDTag],
          null,
        ],
        [
          [manifestDTag],
          [pub],
        ],
      ]);
    },
  );

  test('automatic poll coalesces, manual refresh skips cadence but not relay backoff', () async {
    final root = genesis();
    final relay = TestRelay('poll')..disconnectBeforeEose = true;
    final connection = relay.connect();
    addTearDown(connection.close);
    final journal = MemoryLedgerStore();
    addTearDown(journal.close);
    final secrets = InMemorySecretsStore();
    addTearDown(secrets.close);
    final store = await SyncStore.openNativeMemory();
    addTearDown(store.close);
    var time = 1798171200;
    final engine = GroupSyncEngine(
      groupId: root.groupId,
      groupSecret32: seed,
      ledger: RepositorySyncLedger(journal),
      store: store,
      secretsStore: secrets,
      relays: [connection],
      maxJitterSec: 0,
      nowSec: () => time,
    );
    addTearDown(engine.close);
    final first = engine.syncOnce();
    expect(engine.syncOnce(), same(first));
    expect(await first, PublishResult.deferred);
    expect(relay.queries, hasLength(1));
    expect(await engine.syncOnce(), PublishResult.deferred);
    expect(relay.queries, hasLength(1));
    time += 29;
    expect(await engine.synchronize(force: true), PublishResult.deferred);
    expect(relay.queries, hasLength(1));
    time++;
    relay.disconnectBeforeEose = false;
    await engine.synchronize(force: true);
    final pollCount = relay.queries.length;
    expect(pollCount, greaterThan(1));
    await engine.syncOnce();
    expect(relay.queries, hasLength(pollCount));
    await engine.synchronize(force: true);
    expect(relay.queries, hasLength(pollCount + 1));
  });

  test('SQLite UUID reset preserves the writer reservation', () async {
    final store = await SyncStore.openNativeMemory();
    final group = GroupId.hash([1]);
    try {
      expect(await store.observeLedger('one'), isTrue);
      await store.writeCursor(group, {'lastPeerSeq': 99});
      await store.writeWriter(
        group,
        {'seq': 11, 'time': 1234},
        expectedRevision: 0,
        reserve: true,
      );
      await expectLater(
        () => store.writeWriter(
          group,
          {'seq': 1},
          expectedRevision: 0,
          reserve: true,
        ),
        throwsStateError,
      );
      expect(await store.observeLedger('one'), isFalse);
      expect(await store.readCursor(group), {'lastPeerSeq': 99});
      expect(await store.observeLedger('restored'), isTrue);
      expect(await store.readCursor(group), isEmpty);
      expect(await store.readWriter(group), {
        'seq': 11,
        'time': 1234,
        'revision': 1,
      });
    } finally {
      await store.close();
    }
  });

  test('encrypted sync.sqlite reopens and rejects a wrong key', () async {
    final dir = await _scratch();
    final file = File('${dir.path}/sync.sqlite');
    final right = InMemorySecretsStore();
    final wrong = InMemorySecretsStore();
    final group = GroupId.hash([2]);
    try {
      await right.write('db.v1/sync', Uint8List(32)..[0] = 1);
      await wrong.write('db.v1/sync', Uint8List(32)..[0] = 2);
      final keys = BagatelleKeyManager(right);
      final store = await SyncStore.openNative(file.path, keys);
      try {
        await store.observeLedger('original');
        await store.writeWriter(
          group,
          {'seq': 2, 'time': 1234},
          expectedRevision: 0,
          reserve: true,
        );
      } finally {
        await store.close();
      }
      final header = await file
          .openRead(0, 16)
          .expand((bytes) => bytes)
          .toList();
      expect(header.length, 16);
      expect(String.fromCharCodes(header), isNot('SQLite format 3\u0000'));
      final reopened = await SyncStore.openNative(file.path, keys);
      try {
        expect(await reopened.readWriter(group), {
          'seq': 2,
          'time': 1234,
          'revision': 1,
        });
      } finally {
        await reopened.close();
      }
      await expectLater(
        () => SyncStore.openNative(file.path, BagatelleKeyManager(wrong)),
        throwsA(
          isA<SqliteException>().having(
            (error) => error.resultCode,
            'resultCode',
            SqlError.SQLITE_NOTADB,
          ),
        ),
      );
    } finally {
      right.close();
      wrong.close();
      await dir.delete(recursive: true);
    }
  });
  test('local write receipts survive encrypted SQLite reopen', () async {
    final dir = await _scratch();
    addTearDown(() => dir.delete(recursive: true));
    final keysStore = InMemorySecretsStore();
    addTearDown(keysStore.close);
    final keys = BagatelleKeyManager(keysStore);
    final root = genesis();
    final group = root.groupId;
    Future<void> withStore(Future<void> Function(SyncStore) run) async {
      final store = await SyncStore.openNative('${dir.path}/sync.sqlite', keys);
      try {
        await run(store);
      } finally {
        await store.close();
      }
    }

    await withStore((store) => store.recordLocalWrite('old', root));
    await withStore((store) async {
      final expected = {root.opId.toHex()};
      expect(await store.readUnsharedLocalWrites('old', group), expected);
      expect(await store.readUnsharedLocalWrites('new', group), isEmpty);
      await store.recordSharedWrites('new', group, expected);
      expect(await store.readUnsharedLocalWrites('old', group), expected);
      await store.recordSharedWrites('old', group, expected);
    });
    await withStore((store) async {
      expect(await store.readUnsharedLocalWrites('old', group), isEmpty);
    });
  });

  test('a second native owner cannot prune a live origin reservation', () async {
    final dir = await _scratch();
    addTearDown(() => dir.delete(recursive: true));
    final secrets = InMemorySecretsStore();
    addTearDown(secrets.close);
    final keys = BagatelleKeyManager(secrets);
    final path = '${dir.path}/sync.sqlite';
    final first = await SyncStore.openNative(path, keys);
    addTearDown(first.close);
    final second = await SyncStore.openNative(path, keys);
    addTearDown(second.close);
    final root = genesis();
    final op = sign(root, expense());
    final group = root.groupId;

    // Begin examining a missing marker, then let the other connection reserve
    // its operation before the journal snapshot can include the pending write.
    await second.prepareLocalWrites('ledger', group, () async {
      await first.recordLocalWrite('ledger', op);
      return {root.opId.toHex()};
    });
    expect(await first.readUnsharedLocalWrites('ledger', group), {
      op.opId.toHex(),
    });

    // Now the marker exists; absence from the journal still isn't proof that
    // a reservation from the other owner was abandoned.
    await second.prepareLocalWrites('ledger', group, () async => {
      root.opId.toHex(),
    });
    expect(await first.readUnsharedLocalWrites('ledger', group), {
      op.opId.toHex(),
    });
  });
}

Future<Directory> _scratch() async {
  final session = Platform.environment['OPENCODE_SESSION_ID'];
  if (session == null) {
    return Directory.systemTemp.createTemp('bagatelle_sync_');
  }
  final base = await Directory('/tmp/opencode/$session')
      .create(recursive: true);
  return base.createTemp('sync-db-test-');
}
