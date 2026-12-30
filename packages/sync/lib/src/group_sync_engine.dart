import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';

import 'backup.dart';
import 'backup_worker_inline.dart'
    if (dart.library.io) 'backup_worker_native.dart';
import 'envelope.dart';
import 'payloads.dart';
import 'relay.dart';
import 'sync_store.dart';

const discoveryTagMessage = 'bagatelle-discovery-v1';
final _discoveryContext = utf8.encode(discoveryTagMessage);
const _retention = 90 * 24 * 60 * 60;
const _renewBefore = 7 * 24 * 60 * 60;
const _maxIngestedChunks = 2048;
const _relayBackoffSeconds = 30;

enum PublishResult { unchanged, deferred, noRelayAccepted, advertised }

/// The engine uses a narrow journal interface so platforms can supply either
/// an actual LedgerRepository or a volatile adapter.
abstract interface class SyncLedger {
  String get instanceUuid;
  Future<List<LedgerOpEntry>> readEntries(GroupId group);
  Future<LocalLedgerGroup?> readLocalGroup(GroupId group);
  Future<void> merge(Iterable<LedgerOpEntry> entries);
}

final class RepositorySyncLedger implements SyncLedger {
  const RepositorySyncLedger(this.repository);
  final GroupLedgerStore repository;

  @override
  String get instanceUuid => repository.instanceUuid;

  @override
  Future<List<LedgerOpEntry>> readEntries(GroupId group) async =>
      (await repository.readOps(group)).map((row) => row.entry).toList();

  @override
  Future<LocalLedgerGroup?> readLocalGroup(GroupId group) =>
      repository.readLocalGroup(group);

  @override
  Future<void> merge(Iterable<LedgerOpEntry> entries) =>
      repository.merge(entries);
}

final class GroupSyncEngine {
  GroupSyncEngine({
    required this.groupId,
    required Uint8List groupSecret32,
    required this.ledger,
    required this.store,
    required SecretsStore secretsStore,
    required Iterable<RelayConnection> relays,
    this.maxJitterSec = 30,
    this.minPollInterval = defaultPollInterval,
    int Function()? nowSec,
    int Function(int)? randomBelow,
  }) : _secrets = secretsStore,
       _keys = BagatelleKeyManager(secretsStore),
       _codec = EnvelopeCodec(groupSecret32),
       _discoverySecret = Uint8List.fromList(groupSecret32),
       _relays = {for (final relay in relays) relay.url: relay}.values.toList(),
       _now = nowSec ?? (() => DateTime.now().millisecondsSinceEpoch ~/ 1000),
       _randomBelow = randomBelow ?? Random.secure().nextInt {
    if (maxJitterSec < 0 || maxJitterSec > 86400) {
      throw ArgumentError('Invalid manifest jitter window');
    }
    if (minPollInterval.isNegative) {
      throw ArgumentError('Negative relay poll interval');
    }
    store.claim(groupId);
  }

  final GroupId groupId;
  static const defaultPollInterval = Duration(seconds: 15);
  final SyncLedger ledger;
  final SyncStore store;
  final int maxJitterSec;
  final Duration minPollInterval;
  final SecretsStore _secrets;
  final BagatelleKeyManager _keys;
  final EnvelopeCodec _codec;
  final Uint8List _discoverySecret;
  final List<RelayConnection> _relays;
  final int Function() _now;
  final int Function(int) _randomBelow;
  late final Future<String> _discoveryTag = _keys
      .computeDiscoveryTag(_discoverySecret, _discoveryContext)
      .then(encodeLowerHex);
  Future<void> _tail = Future.value();
  String? _checkedWriter;
  _Bundle? _unpersistedManifestAck;
  bool _closed = false;
  Future<PublishResult>? _poll;
  bool _respectRelayBackoff = false;
  int? _nextPollAt;
  int _nextPushAt = 0;
  final _relayRetryAt = <RelayConnection, int>{};

  Future<PublishResult> syncOnce() => synchronize();

  Duration get ordinaryPollDelay =>
      Duration(seconds: max(0, (_nextPollAt ?? 0) - _now()));

  Duration get pendingPublishDelay =>
      Duration(seconds: max(0, _nextPushAt - _now()));

  /// Manual refresh skips ordinary polling cadence, not relay backoff.
  Future<PublishResult> synchronize({bool force = false}) {
    if (_closed) return Future.error(StateError('Group sync engine is closed'));
    if (_poll case final pending?) return pending;
    final now = _now();
    if (!force && (_nextPollAt ?? now) > now) {
      return Future.value(PublishResult.deferred);
    }
    return _poll = _automaticRelayWork(() async {
      final interval = (minPollInterval.inMicroseconds + 999999) ~/ 1000000;
      _nextPollAt = _now() + interval;
      await _pull();
      if (_pollRelays.isEmpty) return PublishResult.deferred;
      return _publish();
    }).whenComplete(() => _poll = null);
  }

  /// Publish local changes without discovering peer manifests or consuming a
  /// poll slot. Writer reservation recovery can still query our own manifests.
  Future<PublishResult> publishPending() => _automaticRelayWork(() {
    final now = _now();
    if (_nextPushAt > now) return Future.value(PublishResult.deferred);
    // Keep a burst of local writes from replacing manifests every debounce.
    _nextPushAt = now + 2;
    return _publish();
  });

  Future<PublishResult> _automaticRelayWork(
    Future<PublishResult> Function() work,
  ) => _serial(() async {
    if (_relays.isEmpty) return PublishResult.noRelayAccepted;
    _respectRelayBackoff = true;
    try {
      if (_pollRelays.isEmpty) return PublishResult.deferred;
      return await work();
    } finally {
      _respectRelayBackoff = false;
    }
  });

  // Lower-level pull/publish operations remain explicit, unthrottled calls.
  Iterable<RelayConnection> get _pollRelays => !_respectRelayBackoff
      ? _relays
      : _relays.where((relay) => (_relayRetryAt[relay] ?? _now()) <= _now());

  Future<RelayQueryResult> _query(
    RelayConnection relay,
    JsonObject filter,
  ) async {
    final result = await relay.queryWithStatus(filter);
    if (_respectRelayBackoff && !result.completedEose) {
      _relayRetryAt[relay] = _now() + _relayBackoffSeconds;
    }
    return result;
  }

  Future<bool> _sendTo(RelayConnection relay, NostrNip01Event event) async {
    final accepted = await relay.publish(event);
    if (_respectRelayBackoff && !accepted) {
      _relayRetryAt[relay] = _now() + _relayBackoffSeconds;
    }
    return accepted;
  }

  Future<void> pull() => _serial(_pull);
  Future<PublishResult> publish() => _serial(_publish);

  /// Carry already received cores forward if the original device will not
  /// refresh them. Ordinary sync continues to suppress newly received echoes.
  Future<PublishResult> refreshRetention() => _serial(() async {
    final cursor = await _readCursor();
    for (final entry in await ledger.readEntries(groupId)) {
      final id = entry.op.opId.toHex();
      if (cursor.remote.contains(id)) cursor.retained.add(id);
    }
    await store.writeCursor(groupId, cursor.toJson());
    return _publish();
  });

  /// Starts a live subscription for one of the configured relay connections.
  /// The caller owns the subscription and can reconnect it on stream closure.
  Stream<void> watchLive(RelayConnection relay) async* {
    if (!_relays.contains(relay)) throw ArgumentError('Unknown relay');
    final tag = await _discoveryTag;
    await for (final event in relay.watch({
      'kinds': [liveKind],
      '#t': [tag],
      'limit': 0,
    })) {
      await _serial(() => _receiveLive(event));
      yield null;
    }
  }

  Future<void> broadcastLive(SignedLedgerOp op) => _serial(() async {
    if (op.groupId != groupId) throw ArgumentError('Wrong live group');
    if (_relays.isEmpty) return;
    final pair = await _keys.getOrCreateOuterNostrKeypair(groupId);
    final tag = await _discoveryTag;
    final cursor = await _readCursor();
    if (cursor.remote.contains(op.opId.toHex())) return;
    final bytes = await _codec.sealLive(
      jsonBytes(
        LedgerWireCodec.encodeEntry(LedgerOpEntry(op), includeOpenings: false),
      ),
      outerPubkeyHex: encodeLowerHex(pair.xOnlyPubkey32),
    );
    final event = NostrNip01Event.sign(
      keypair: pair,
      createdAt: _now(),
      kind: liveKind,
      tags: [
        ['t', tag],
      ],
      content: base64Encode(bytes),
    );
    await Future.wait(_relays.map((relay) => relay.publish(event)));
  });

  /// Call only once the user actually saved a backup with this frontier.
  Future<void> noteBackupExported(String frontier) => _serial(() async {
    decodeLowerHex(frontier, length: 32);
    final cursor = await _readCursor();
    cursor.backup = frontier;
    await store.writeCursor(groupId, cursor.toJson());
  });

  /// Backup and relay health are independent: do not hide a peer ACK just
  /// because the user also saved a backup.
  Future<bool> backupCoversCurrentLedger() => _serial(() async {
    final cursor = await _readCursor();
    return _backupCovers(cursor, await ledger.readEntries(groupId));
  });

  Future<DurabilityState> durability() => _serial(() async {
    if (!_secrets.isPersistent) return DurabilityState.temporaryBrowserSession;
    final cursor = await _readCursor();
    final writer = await _readWriter();
    final all = await ledger.readEntries(groupId);
    final snapshot = _Snapshot(all, cursor);
    final bundle = writer.advertised;
    if (writer.ledgerUuid == ledger.instanceUuid &&
        bundle != null &&
        bundle.snapshot == snapshot.fingerprint &&
        bundle.expires > _now() &&
        bundle.chunks.isNotEmpty) {
      if (cursor.peers.entries.any(
        (peer) =>
            peer.key != writer.pubkey &&
            peer.value.complete &&
            peer.value.acks[writer.pubkey] == bundle.frontier,
      )) {
        return DurabilityState.syncedWithPeers;
      }
      final availableRelays = _relays
          .map((relay) => _relayIdentity(relay.url))
          .toSet();
      if (bundle.relays.intersection(availableRelays).length >= 2) {
        return DurabilityState.relayed;
      }
    }
    if (await _backupCovers(cursor, all)) return DurabilityState.backupExported;
    return DurabilityState.savedLocally;
  });

  Future<bool> _backupCovers(_Cursor cursor, List<LedgerOpEntry> all) async {
    if (cursor.backup == null) return false;
    final local = await ledger.readLocalGroup(groupId);
    return Bytes32.sha256(backupBody(groupId, local, all)).toHex() ==
        cursor.backup;
  }

  Future<_Cursor> _readCursor() async {
    await store.observeLedger(ledger.instanceUuid);
    return _Cursor.fromJson(await store.readCursor(groupId));
  }

  Future<_Writer> _readWriter() async =>
      _Writer.decode(await store.readWriter(groupId));

  Future<void> _pull() async {
    if (_relays.isEmpty) return;
    final cursor = await _readCursor();
    final writer = await _readWriter();
    final ownKey = await _keys.getOrCreateOuterNostrKeypair(groupId);
    final tag = await _discoveryTag;
    final own = {...writer.previousKeys, encodeLowerHex(ownKey.xOnlyPubkey32)};
    final knownPeers = cursor.peers.keys.toList()..sort();
    final matches = await Future.wait([
      for (final relay in _pollRelays) ...[
        _query(relay, {
          'kinds': [historyKind],
          '#t': [tag],
          '#d': [manifestDTag],
          'limit': 1024,
        }),
        // Keep known authors out of the public discovery result budget.
        for (var i = 0; i < knownPeers.length; i += 64)
          _query(relay, {
            'kinds': [historyKind],
            'authors': knownPeers.skip(i).take(64).toList(),
            '#d': [manifestDTag],
            'limit': 1024,
          }),
      ],
    ]);
    final latest = <String, Map<String, _PeerManifest>>{};
    for (final event in {
      for (final event in matches.expand((view) => view.events))
        event.id: event,
    }.values) {
      if (own.contains(event.pubkey)) continue;
      final found = await _readManifest(event);
      if (found == null) continue;
      final high = latest[event.pubkey];
      final known =
          high?.values.first.seq ?? cursor.peers[event.pubkey]?.seq ?? 0;
      if (found.seq < known) continue;
      if (high == null || found.seq > known) {
        latest[event.pubkey] = {event.id: found};
      } else {
        high[event.id] = found;
      }
    }
    Map<OpId, SignedLedgerOp>? knownOps;
    for (final entry in latest.entries) {
      final pubkey = entry.key;
      final candidates = entry.value;
      final previous = cursor.peers[pubkey];
      final next = candidates.values.first;
      final activeAt = min(next.event.createdAt, _now());
      if (previous != null && next.seq < previous.seq) continue;
      if (candidates.length != 1 ||
          (previous?.seq == next.seq && previous?.eventId != next.event.id)) {
        cursor.peers[pubkey] = _Peer(seq: next.seq, activeAt: activeAt);
        await store.writeCursor(groupId, cursor.toJson());
        continue;
      }
      if (previous?.seq == next.seq && previous!.complete) continue;
      // Persist the high-water mark even when a chunk is temporarily absent.
      cursor.peers[pubkey] = _Peer(
        seq: next.seq,
        eventId: next.event.id,
        activeAt: activeAt,
      );
      await store.writeCursor(groupId, cursor.toJson());
      if (!await _ingestChunks(
        cursor,
        pubkey,
        tag,
        next.manifest.chunks,
        knownOps ??= await _readKnownOps(),
      )) {
        continue;
      }
      cursor.peers[pubkey] = _Peer(
        seq: next.seq,
        eventId: next.event.id,
        activeAt: activeAt,
        frontier: next.manifest.frontier,
        acks: next.manifest.acknowledgements,
      );
      await store.writeCursor(groupId, cursor.toJson());
    }
  }

  Future<bool> _verifyDiscoveryTag(NostrNip01Event event) async {
    final tag = event.tag('t');
    return tag != null &&
        await _keys.verifyDiscoveryTag(
          _discoverySecret,
          _discoveryContext,
          decodeLowerHex(tag, length: 32),
        );
  }

  Future<_PeerManifest?> _readManifest(NostrNip01Event event) async {
    try {
      if (!await _verifyDiscoveryTag(event)) return null;
      final opened = await _codec.open(
        event.envelope(),
        expectedType: SyncPayloadType.manifest,
        outerPubkeyHex: event.pubkey,
        kind: event.kind,
        dTag: event.tag('d'),
      );
      final manifest = SyncManifest.decode(opened.body);
      if (manifest.groupId != groupId) return null;
      return _PeerManifest(event, opened.manifestSeq!, manifest);
    } on Object {
      // Unauthenticated or malformed payloads never advance a cursor.
      return null;
    }
  }

  Future<bool> _ingestChunks(
    _Cursor cursor,
    String pubkey,
    String tag,
    List<ChunkRef> refs,
    Map<OpId, SignedLedgerOp> knownOps,
  ) async {
    var complete = true;
    for (final ref in refs) {
      // The authenticated envelope also binds the writer and d-tag; the
      // decoded chunk must have the exact operation count claimed here.
      final key =
          '$pubkey:${ref.chunkDTag}:${ref.fullEnvelopeSha256Hex}:${ref.opIdsCount}';
      if (cursor.ingestedChunks.remove(key)) {
        cursor.ingestedChunks.add(key);
        continue;
      }
      final matches = await Future.wait(
        _pollRelays.map(
          (relay) => _query(relay, {
            'kinds': [historyKind],
            'authors': [pubkey],
            '#t': [tag],
            '#d': [ref.chunkDTag],
            'limit': 16,
          }),
        ),
      );
      List<LedgerOpEntry>? chunk;
      for (final event in {
        for (final event in matches.expand((view) => view.events))
          event.id: event,
      }.values) {
        if (event.pubkey != pubkey) continue;
        try {
          if (event.tag('d') != ref.chunkDTag ||
              !await _verifyDiscoveryTag(event)) {
            continue;
          }
          final opened = await _codec.open(
            event.envelope(),
            expectedType: SyncPayloadType.chunk,
            outerPubkeyHex: pubkey,
            kind: event.kind,
            dTag: ref.chunkDTag,
            expectedChunkHashHex: ref.fullEnvelopeSha256Hex,
          );
          chunk = await LedgerWireCodec.decodeChunkAsync(
            opened.body,
            groupId: groupId,
            opIdsCount: ref.opIdsCount,
            knownOps: knownOps,
          );
          break;
        } on Object {
          continue;
        }
      }
      if (chunk == null) {
        complete = false;
        continue;
      }
      await _mergeRemote(cursor, chunk, knownOps);
      await store.recordSharedWrites(
        ledger.instanceUuid,
        groupId,
        chunk.map((entry) => entry.op.opId.toHex()),
      );
      cursor.ingestedChunks.add(key);
      if (cursor.ingestedChunks.length > _maxIngestedChunks) {
        cursor.ingestedChunks.remove(cursor.ingestedChunks.first);
      }
      await store.writeCursor(groupId, cursor.toJson());
    }
    return complete;
  }

  Future<void> _receiveLive(NostrNip01Event event) async {
    final LedgerOpEntry entry;
    try {
      if (!await _verifyDiscoveryTag(event)) return;
      final opened = await _codec.open(
        event.envelope(),
        expectedType: SyncPayloadType.live,
        outerPubkeyHex: event.pubkey,
        kind: event.kind,
        dTag: event.tag('d'),
      );
      entry = LedgerWireCodec.decodeEntry(
        decodeJson(opened.body),
        groupId,
        allowOpenings: false,
      );
    } on Object {
      return;
    }
    await _mergeRemote(await _readCursor(), [entry], await _readKnownOps());
  }

  Future<Map<OpId, SignedLedgerOp>> _readKnownOps() async => {
    for (final entry in await ledger.readEntries(groupId))
      entry.op.opId: entry.op,
  };

  Future<void> _mergeRemote(
    _Cursor cursor,
    List<LedgerOpEntry> entries,
    Map<OpId, SignedLedgerOp> knownOps,
  ) async {
    for (final entry in entries) {
      if (!knownOps.containsKey(entry.op.opId)) {
        cursor.remote.add(entry.op.opId.toHex());
      }
    }
    // Record provenance before merging so a crash cannot echo received ops.
    await store.writeCursor(groupId, cursor.toJson());
    await ledger.merge(entries);
    for (final entry in entries) {
      knownOps.putIfAbsent(entry.op.opId, () => entry.op);
    }
  }

  Future<PublishResult> _publish() async {
    if (_relays.isEmpty) return PublishResult.noRelayAccepted;
    if (_unpersistedManifestAck case final bundle?) {
      // Do not replace the reservation while its accepted coverage is still
      // only in memory. The ACK is already proven; no relay query is needed.
      await _persistManifestAck(bundle);
    }
    final cursor = await _readCursor();
    final tag = await _discoveryTag;
    final writer = await _readWriter();
    var pair = await _keys.getOrCreateOuterNostrKeypair(groupId);
    var pubkey = encodeLowerHex(pair.xOnlyPubkey32);
    final snapshot = _Snapshot(await ledger.readEntries(groupId), cursor);
    final pendingAtStartup = writer.pending;
    final checkedAt = _now();
    final canRetryUnadvertised =
        pendingAtStartup != null &&
        pendingAtStartup.snapshot == snapshot.fingerprint &&
        pendingAtStartup.event.createdAt <= checkedAt &&
        pendingAtStartup.expires > checkedAt + _renewBefore;
    final safeIdentity =
        writer.ledgerUuid == ledger.instanceUuid && writer.pubkey == pubkey;
    final mustRotate =
        !safeIdentity ||
        writer.time > checkedAt + 60 ||
        writer.seq == 0xffffffff;
    if (mustRotate || (writer.seq > 0 && _checkedWriter != pubkey)) {
      final status = await _reconcileWriter(
        writer,
        pubkey,
        tag,
        canRetryUnadvertised: canRetryUnadvertised,
      );
      if (status == _WriterStatus.unreachable) return PublishResult.deferred;
      if (mustRotate || status == _WriterStatus.unreconciled) {
        // No trustworthy reservation: retire this key rather than guess a
        // sequence from an incomplete (or maliciously withheld) relay view.
        _prepareRetiredDeletions(writer, pair, pubkey);
        await _saveWriter(writer, reserve: true);
        writer.previousKeys.addAll([
          pubkey,
          if (writer.pubkey != null) writer.pubkey!,
        ]);
        pair = await _keys.rotateOuterNostrKeypair(groupId);
        pubkey = encodeLowerHex(pair.xOnlyPubkey32);
        writer.reset(pubkey, ledger.instanceUuid);
        await _saveWriter(writer, reserve: true);
      }
    }
    _checkedWriter = pubkey;
    final now = _now();
    final activePeers =
        cursor.peers.entries.where((peer) => peer.value.complete).toList()
          ..sort((a, b) {
            final byActivity = b.value.activeAt.compareTo(a.value.activeAt);
            return byActivity == 0 ? a.key.compareTo(b.key) : byActivity;
          });
    final ackCandidates = {
      for (final peer in activePeers.take(SyncManifest.maxAcknowledgements))
        peer.key: peer.value.frontier!,
    };
    bool ackMatches(_Bundle bundle) =>
        _ackFingerprint(
          _fitAcks(
            ackCandidates,
            bundle.refs.map((ref) => ref.toJson()).toList(),
          ),
        ) ==
        bundle.acks;
    final prior = writer.advertised;
    final pending = writer.pending;
    if (pending == null &&
        prior != null &&
        (writer.retiredDeletions.isNotEmpty || writer.obsolete.isNotEmpty) &&
        prior.snapshot == snapshot.fingerprint &&
        ackMatches(prior) &&
        prior.expires > now + _renewBefore &&
        prior.event.createdAt <= now) {
      return _advertise(writer, pair, prior);
    }
    if (pending != null &&
        pending.snapshot == snapshot.fingerprint &&
        pending.expires > now + _renewBefore &&
        pending.event.createdAt <= now &&
        (pending.relays.isEmpty || ackMatches(pending))) {
      return _advertise(writer, pair, pending);
    }
    if (pending == null &&
        prior != null &&
        prior.snapshot == snapshot.fingerprint &&
        ackMatches(prior) &&
        prior.expires > now + _renewBefore &&
        prior.event.createdAt <= now &&
        prior.relays.containsAll(
          _relays.map((relay) => _relayIdentity(relay.url)),
        )) {
      return PublishResult.unchanged;
    }
    final floor = writer.time + 1;
    if (floor > now) return PublishResult.deferred;
    final jitter = _randomBelow(maxJitterSec + 1);
    if (jitter < 0 || jitter > maxJitterSec) {
      throw StateError('Invalid jitter sample');
    }
    final time = max(floor, now - jitter);
    final expires = now + _retention;
    final previous = writer.pending ?? prior;
    final reusable = previous != null && previous.expires > now + _renewBefore
        ? previous
        : null;
    var plans = await _planChunks(snapshot, reusable);
    // Append-only batching can exhaust manifest space despite a small ledger
    // (e.g. hundreds of single-op writes). Compact only at that wire limit,
    // keeping the previous bundles until the replacement is accepted.
    List<List<Object>> plannedRefs() => [
      for (final plan in plans)
        ['chunk:${'0' * 32}', '0' * 64, plan.body.opIdsCount],
    ];
    if (_manifestBytesWithoutAcks(plannedRefs()) > EnvelopeCodec.maxBodyBytes) {
      plans = await _planChunks(snapshot, null);
    }
    final frame = plannedRefs();
    if (_manifestBytesWithoutAcks(frame) > EnvelopeCodec.maxBodyBytes) {
      throw StateError('Ledger exceeds sync manifest capacity');
    }
    final acks = _fitAcks(ackCandidates, frame);
    // Avoid isolate startup on ordinary appends; large fresh batches must
    // yield while signing so they cannot starve Android's platform thread.
    final offloadSigning =
        plans.where((plan) => plan.reuseIndex == null).length >= 4;
    final chunks = <NostrNip01Event>[];
    final refs = <ChunkRef>[];
    final batches = <_ChunkBatch>[];
    final chunkRelays = <String, Set<String>>{};
    var bundleExpires = expires;
    for (final plan in plans) {
      batches.add(plan.batch);
      if (plan.reuseIndex case final index?) {
        final old = reusable!;
        final event = old.chunks[index];
        chunks.add(event);
        refs.add(old.refs[index]);
        chunkRelays[event.id] = {...old.relays, ...?old.chunkRelays[event.id]};
        bundleExpires = min(bundleExpires, int.parse(event.tag('expiration')!));
        continue;
      }
      final sealed = await _codec.sealChunk(
        plan.body.bytes,
        outerPubkeyHex: pubkey,
      );
      refs.add(
        ChunkRef(
          chunkDTag: sealed.dTag,
          fullEnvelopeSha256Hex: sealed.envelopeSha256Hex,
          opIdsCount: plan.body.opIdsCount,
        ),
      );
      chunks.add(
        await _signHistoryEvent(
          pair,
          time,
          tag,
          sealed.dTag,
          expires,
          sealed.envelope,
          offload: offloadSigning,
        ),
      );
    }
    final manifest = SyncManifest(
      groupId: groupId,
      chunks: refs,
      acknowledgements: acks,
    );
    final bytes = await _codec.sealManifest(
      manifest.encode(),
      outerPubkeyHex: pubkey,
      manifestSeq: writer.seq + 1,
    );
    final bundle = _Bundle(
      event: await _signHistoryEvent(
        pair,
        time,
        tag,
        manifestDTag,
        expires,
        bytes,
        offload: offloadSigning,
      ),
      chunks: chunks,
      refs: refs,
      expires: bundleExpires,
      frontier: manifest.frontier,
      snapshot: snapshot.fingerprint,
      acks: _ackFingerprint(acks),
      batches: batches,
      chunkRelays: chunkRelays,
    );
    final kept = chunks.map((chunk) => chunk.id).toSet();
    writer.obsolete.removeWhere((id, _) => kept.contains(id));
    for (final previous in [prior, pending].whereType<_Bundle>()) {
      for (final event in previous.chunks) {
        if (event.pubkey == pubkey && !kept.contains(event.id)) {
          writer.obsolete.putIfAbsent(event.id, () => {});
        }
      }
    }
    writer
      ..seq = writer.seq + 1
      ..time = time
      ..pending = bundle;
    if (time > _now()) return PublishResult.deferred;
    await _saveWriter(writer, reserve: true);
    return _advertise(writer, pair, bundle);
  }

  int _manifestBytesWithoutAcks(List<List<Object>> refs) =>
      jsonBytes([groupId.toHex(), refs, <String, String>{}]).length;

  Map<String, String> _fitAcks(
    Map<String, String> candidates,
    List<List<Object>> refs,
  ) {
    var available =
        EnvelopeCodec.maxBodyBytes - _manifestBytesWithoutAcks(refs);
    final acks = <String, String>{};
    for (final entry in candidates.entries) {
      // Subtract the braces already counted in the empty map; add a comma
      // between successive pairs.
      available -=
          jsonBytes({entry.key: entry.value}).length - (acks.isEmpty ? 2 : 1);
      if (available < 0) break;
      acks[entry.key] = entry.value;
    }
    return acks;
  }

  String _ackFingerprint(Map<String, String> acks) => Bytes32.sha256(
    jsonBytes({for (final key in acks.keys.toList()..sort()) key: acks[key]}),
  ).toHex();

  Future<List<_ChunkPlan>> _planChunks(
    _Snapshot snapshot,
    _Bundle? reusable,
  ) async {
    final remaining = {
      for (final entry in snapshot.entries) entry.op.opId.toHex(): entry,
    };
    final plans = <_ChunkPlan>[];
    void addBatch(List<LedgerOpEntry> entries, {_ChunkBatch? old, int? index}) {
      var offset = 0;
      for (final body in LedgerWireCodec.splitChunks(entries)) {
        final batch = _ChunkBatch(
          entries
              .skip(offset)
              .take(body.opIdsCount)
              .map((e) => e.op.opId.toHex())
              .toList(),
          Bytes32.sha256(body.bytes).toHex(),
        );
        offset += body.opIdsCount;
        plans.add(
          _ChunkPlan(body, batch, batch.digest == old?.digest ? index : null),
        );
      }
    }

    if (reusable != null) {
      for (var index = 0; index < reusable.chunks.length; index++) {
        final batch = reusable.batches.isEmpty
            ? await _readLegacyBatch(reusable, index)
            : reusable.batches[index];
        addBatch(
          [for (final id in batch.ids) ?remaining.remove(id)],
          old: batch,
          index: index,
        );
      }
    }
    addBatch(remaining.values.toList());
    return plans;
  }

  Future<_ChunkBatch> _readLegacyBatch(_Bundle bundle, int index) async {
    final event = bundle.chunks[index];
    final ref = bundle.refs[index];
    final opened = await _codec.open(
      event.envelope(),
      expectedType: SyncPayloadType.chunk,
      outerPubkeyHex: event.pubkey,
      kind: event.kind,
      dTag: ref.chunkDTag,
      expectedChunkHashHex: ref.fullEnvelopeSha256Hex,
    );
    // This is our own authenticated reservation. Only use IDs to locate
    // current ledger entries; compare the whole body before reuse.
    final entries = decodeJson(opened.body) as List<Object?>;
    return _ChunkBatch([
      for (final item in entries) (item as List<Object?>).first as String,
    ], Bytes32.sha256(opened.body).toHex());
  }

  Future<_WriterStatus> _reconcileWriter(
    _Writer writer,
    String pubkey,
    String tag, {
    required bool canRetryUnadvertised,
  }) async {
    final views = await Future.wait(
      _pollRelays.map(
        (relay) => _query(relay, {
          'kinds': [historyKind],
          'authors': [pubkey],
          '#t': [tag],
          '#d': [manifestDTag],
          'limit': 32,
        }),
      ),
    );
    if (!views.any((view) => view.completedEose)) {
      return _WriterStatus.unreachable;
    }
    final currentId = (writer.pending ?? writer.advertised)?.event.id;
    final advertisedId = writer.advertised?.event.id;
    var sawKnown = false;
    var conflict = false;
    for (final event in {
      for (final candidate in views.expand((view) => view.events))
        if (candidate.pubkey == pubkey) candidate.id: candidate,
    }.values) {
      final revealed = await _readManifest(event);
      if (revealed == null) continue;
      final bundle = event.id == writer.pending?.event.id
          ? writer.pending
          : event.id == advertisedId
          ? writer.advertised
          : null;
      if (bundle != null) {
        sawKnown = true;
        // The authenticated event matches our exact saved manifest. Recover
        // the receipt even if the process stopped before saving the first ACK.
        await _recordBundleReceipt(bundle);
      }
      if (revealed.seq > writer.seq ||
          event.createdAt > writer.time ||
          (revealed.seq == writer.seq && event.id != currentId)) {
        conflict = true;
      }
    }
    // If previous publication was recorded but cannot be reconciled with a
    // relay, retire the writer. An unadvertised reservation may be retried
    // verbatim: it has never been used for a different payload locally.
    return conflict ||
            (!sawKnown && (advertisedId != null || !canRetryUnadvertised))
        ? _WriterStatus.unreconciled
        : _WriterStatus.reconciled;
  }

  Future<void> _recordBundleReceipt(_Bundle bundle) async {
    final batches = bundle.batches.isNotEmpty
        ? bundle.batches
        : [
            for (var i = 0; i < bundle.chunks.length; i++)
              await _readLegacyBatch(bundle, i),
          ];
    await store.recordSharedWrites(
      ledger.instanceUuid,
      groupId,
      batches.expand((batch) => batch.ids),
    );
  }

  Future<void> _persistManifestAck(_Bundle bundle) async {
    _unpersistedManifestAck = bundle;
    await _recordBundleReceipt(bundle);
    _unpersistedManifestAck = null;
  }

  void _prepareRetiredDeletions(
    _Writer writer,
    Secp256k1Keypair pair,
    String pubkey,
  ) {
    final ids = {
      if (writer.pubkey == pubkey) ...writer.obsolete.keys,
      for (final bundle in [
        writer.pending,
        writer.advertised,
      ].whereType<_Bundle>())
        for (final event in [bundle.event, ...bundle.chunks])
          if (event.pubkey == pubkey) event.id,
    }.toList();
    for (var offset = 0; offset < ids.length; offset += 128) {
      final deletion = NostrNip01Event.sign(
        keypair: pair,
        createdAt: _now(),
        kind: 5,
        tags: [
          for (final id in ids.skip(offset).take(128)) ['e', id],
        ],
      );
      if (!writer.retiredDeletions.any(
        (entry) => entry.event.id == deletion.id,
      )) {
        writer.retiredDeletions.add(_RetiredDeletion(deletion));
      }
    }
  }

  Future<void> _saveWriter(_Writer writer, {bool reserve = false}) async {
    writer.revision = await store.writeWriter(
      groupId,
      writer.toJson(),
      expectedRevision: writer.revision,
      reserve: reserve,
    );
  }

  Future<PublishResult> _advertise(
    _Writer writer,
    Secp256k1Keypair pair,
    _Bundle pending,
  ) async {
    if (pending.event.createdAt > _now()) return PublishResult.deferred;
    const chunksPerCheckpoint = 8;
    var chunksSinceCheckpoint = 0;
    Future<void>? checkpoint;
    Future<void> saveChunkProgress() {
      chunksSinceCheckpoint = 0;
      return checkpoint = (checkpoint ?? Future<void>.value()).then(
        (_) => _saveWriter(writer),
      );
    }

    Future<void>? recordReceipt;
    final accepted = await Future.wait(
      _pollRelays.map((relay) async {
        final identity = _relayIdentity(relay.url);
        if (pending.relays.contains(identity)) return null;
        // A manifest goes only to relays that have accepted every referenced
        // chunk, never a union of disjoint partial acknowledgements.
        for (final chunk in pending.chunks) {
          final acknowledgements = pending.chunkRelays.putIfAbsent(
            chunk.id,
            () => {},
          );
          if (acknowledgements.contains(identity)) continue;
          if (!await _sendTo(relay, chunk)) return null;
          acknowledgements.add(identity);
          if (++chunksSinceCheckpoint >= chunksPerCheckpoint ||
              checkpoint == null) {
            await saveChunkProgress();
          }
        }
        if (chunksSinceCheckpoint > 0) {
          await saveChunkProgress();
        } else {
          await checkpoint;
        }
        if (!await _sendTo(relay, pending.event)) return null;
        // The first manifest ACK covers exactly this bundle, not later local
        // writes. Chunk ACKs and ephemeral live delivery do not count.
        await (recordReceipt ??= _persistManifestAck(pending));
        return relay;
      }),
    );
    final newlyAccepted = accepted.whereType<RelayConnection>().toList();
    pending.relays.addAll(
      newlyAccepted.map((relay) => _relayIdentity(relay.url)),
    );
    if (pending.relays.isEmpty) {
      if (chunksSinceCheckpoint > 0) await saveChunkProgress();
      return PublishResult.noRelayAccepted;
    }
    writer.advertised = pending;
    if (pending.relays.containsAll(
      _relays.map((relay) => _relayIdentity(relay.url)),
    )) {
      writer.pending = null;
    }
    await _saveWriter(writer);
    final relayIds = _relays.map((relay) => _relayIdentity(relay.url)).toSet();
    for (final relay in _pollRelays.toList()) {
      final identity = _relayIdentity(relay.url);
      if (!pending.relays.contains(identity)) continue;
      for (final deletion in writer.retiredDeletions) {
        if (deletion.relays.contains(identity)) continue;
        if (!await _sendTo(relay, deletion.event)) break;
        deletion.relays.add(identity);
        await _saveWriter(writer);
      }
    }
    writer.retiredDeletions.removeWhere(
      (deletion) => deletion.relays.containsAll(relayIds),
    );
    await _saveWriter(writer);
    // Bound tags and issue deletion only after this writer's replacement was
    // accepted on this relay. Never delete a replaced manifest or peer event.
    if (writer.obsolete.isNotEmpty) {
      final relayIds = _relays
          .map((relay) => _relayIdentity(relay.url))
          .toSet();
      for (final relay in _pollRelays.toList()) {
        final identity = _relayIdentity(relay.url);
        if (!pending.relays.contains(identity)) continue;
        final ids = writer.obsolete.entries
            .where((entry) => !entry.value.contains(identity))
            .map((entry) => entry.key)
            .toList();
        for (var i = 0; i < ids.length; i += 128) {
          final batch = ids.skip(i).take(128);
          final event = NostrNip01Event.sign(
            keypair: pair,
            createdAt: _now(),
            kind: 5,
            tags: [
              for (final id in batch) ['e', id],
            ],
          );
          if (!await _sendTo(relay, event)) break;
          for (final id in batch) {
            writer.obsolete[id]!.add(identity);
          }
        }
      }
      writer.obsolete.removeWhere((_, relays) => relays.containsAll(relayIds));
      await _saveWriter(writer);
    }
    return PublishResult.advertised;
  }

  Future<T> _serial<T>(Future<T> Function() action) {
    if (_closed) return Future.error(StateError('Group sync engine is closed'));
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _tail;
    _discoverySecret.fillRange(0, _discoverySecret.length, 0);
    store.release(groupId);
  }
}

enum _WriterStatus { unreachable, unreconciled, reconciled }

String _relayIdentity(Uri url) =>
    '${url.scheme}://${url.host.toLowerCase()}:${url.hasPort ? url.port : 443}';

Future<NostrNip01Event> _signHistoryEvent(
  Secp256k1Keypair pair,
  int time,
  String tag,
  String d,
  int expires,
  Uint8List envelope, {
  required bool offload,
}) async {
  NostrNip01Event sign() => NostrNip01Event.sign(
    keypair: pair,
    createdAt: time,
    kind: historyKind,
    tags: [
      ['d', d],
      ['t', tag],
      ['expiration', '$expires'],
    ],
    content: base64Encode(envelope),
  );
  return offload ? runBackupDecode(sign) : sign();
}

final class _Snapshot {
  _Snapshot(List<LedgerOpEntry> all, _Cursor cursor)
    : entries = LedgerWireCodec.orderedSnapshot(
        all.where((entry) {
          final id = entry.op.opId.toHex();
          return !cursor.remote.contains(id) || cursor.retained.contains(id);
        }),
      );
  final List<LedgerOpEntry> entries;
  late final String fingerprint = Bytes32.sha256(
    jsonBytes(entries.map(LedgerWireCodec.encodeEntry).toList()),
  ).toHex();
}

final class _PeerManifest {
  const _PeerManifest(this.event, this.seq, this.manifest);
  final NostrNip01Event event;
  final int seq;
  final SyncManifest manifest;
}

final class _Peer {
  const _Peer({
    required this.seq,
    this.eventId,
    this.frontier,
    this.activeAt = 0,
    this.acks = const {},
  });

  factory _Peer.fromJson(JsonObject json) => _Peer(
    seq: json['seq'] as int,
    eventId: json['id'] as String?,
    frontier: json['frontier'] as String?,
    activeAt: json['activeAt'] as int? ?? 0,
    acks: _object(json['acks']).cast<String, String>(),
  );

  final int seq;
  final String? eventId;
  final String? frontier;
  final int activeAt;
  final Map<String, String> acks;
  bool get complete => frontier != null;

  JsonObject toJson() => {
    'seq': seq,
    'id': eventId,
    'frontier': frontier,
    'activeAt': activeAt,
    'acks': acks,
  };
}

final class _Cursor {
  _Cursor.fromJson(JsonObject json)
    : peers = _object(
        json['peers'],
      ).map((key, value) => MapEntry(key, _Peer.fromJson(value as JsonObject))),
      remote = _list(json['remote']).cast<String>().toSet(),
      retained = _list(json['retained']).cast<String>().toSet(),
      ingestedChunks = _list(json['ingestedChunks'])
          .take(_maxIngestedChunks)
          .cast<String>()
          .toSet(),
      backup = json['backup'] as String?;

  final Map<String, _Peer> peers;
  final Set<String> remote;
  final Set<String> retained;
  final Set<String> ingestedChunks;
  String? backup;

  JsonObject toJson() => {
    'peers': peers.map((key, peer) => MapEntry(key, peer.toJson())),
    'remote': remote.toList(),
    'retained': retained.toList(),
    'ingestedChunks': ingestedChunks.toList(),
    'backup': backup,
  };
}

final class _Writer {
  // Bundle decoding verifies the signature of every stored outer event.
  // Keep every check. Small records take the existing fast path; a large
  // bundle would otherwise block the native UI through the entire loop.
  static Future<_Writer> decode(JsonObject json) async {
    int signatures(Object? bundle) =>
        bundle is JsonObject ? 1 + _list(bundle['chunks']).length : 0;
    final count =
        signatures(json['pending']) +
        signatures(json['advertised']) +
        _list(json['retiredDeletions']).length;
    if (count <= 4) return _Writer.fromJson(json);
    return runBackupDecode(() => _Writer.fromJson(json));
  }

  _Writer.fromJson(JsonObject json)
    : pubkey = json['pubkey'] as String?,
      revision = json['revision'] as int? ?? 0,
      ledgerUuid = json['ledgerUuid'] as String?,
      seq = json['seq'] as int? ?? 0,
      time = json['time'] as int? ?? -1,
      previousKeys = _list(json['previousKeys']).cast<String>().toSet(),
      obsolete = _object(
        json['obsolete'],
      ).map((id, relays) => MapEntry(id, _list(relays).cast<String>().toSet())),
      retiredDeletions = _list(json['retiredDeletions'])
          .map((entry) => _RetiredDeletion.fromJson(entry as JsonObject))
          .toList(),
      pending = _Bundle.maybeDecode(json['pending']),
      advertised = _Bundle.maybeDecode(json['advertised']);

  String? pubkey;
  int revision;
  String? ledgerUuid;
  int seq;
  int time;
  final Set<String> previousKeys;
  final Map<String, Set<String>> obsolete;
  final List<_RetiredDeletion> retiredDeletions;
  _Bundle? pending;
  _Bundle? advertised;

  void reset(String key, String uuid) {
    pubkey = key;
    ledgerUuid = uuid;
    seq = 0;
    time = -1;
    pending = null;
    advertised = null;
    obsolete.clear();
  }

  JsonObject toJson() => {
    'pubkey': pubkey,
    'ledgerUuid': ledgerUuid,
    'seq': seq,
    'time': time,
    'previousKeys': previousKeys.toList(),
    'obsolete': obsolete.map((id, relays) => MapEntry(id, relays.toList())),
    'retiredDeletions': retiredDeletions
        .map((entry) => entry.toJson())
        .toList(),
    'pending': pending?.toJson(),
    'advertised': advertised?.toJson(),
  };
}

final class _RetiredDeletion {
  _RetiredDeletion(this.event, [Set<String>? relays]) : relays = relays ?? {};

  factory _RetiredDeletion.fromJson(JsonObject json) => _RetiredDeletion(
    NostrNip01Event.fromJson(json['event']),
    _list(json['relays']).cast<String>().toSet(),
  );

  final NostrNip01Event event;
  final Set<String> relays;

  JsonObject toJson() => {'event': event.toJson(), 'relays': relays.toList()};
}

final class _Bundle {
  _Bundle({
    required this.event,
    required this.chunks,
    required this.refs,
    required this.expires,
    required this.frontier,
    required this.snapshot,
    required this.acks,
    required this.batches,
    required this.chunkRelays,
    Set<String>? relays,
  }) : relays = relays ?? {};

  static _Bundle? maybeDecode(Object? json) => json is! JsonObject
      ? null
      : _Bundle(
          event: NostrNip01Event.fromJson(json['event']),
          chunks: _list(json['chunks']).map(NostrNip01Event.fromJson).toList(),
          refs: _list(json['refs']).map(ChunkRef.fromJson).toList(),
          expires: json['expires'] as int,
          frontier: json['frontier'] as String,
          snapshot: json['snapshot'] as String,
          acks: json['acks'] as String,
          batches: _list(json['batches']).map(_ChunkBatch.fromJson).toList(),
          chunkRelays: _object(json['chunkRelays']).map(
            (id, relays) => MapEntry(id, _list(relays).cast<String>().toSet()),
          ),
          relays: _list(json['relays']).cast<String>().toSet(),
        );

  final NostrNip01Event event;
  final List<NostrNip01Event> chunks;
  final List<ChunkRef> refs;
  final int expires;
  final String frontier;
  final String snapshot;
  final String acks;
  final List<_ChunkBatch> batches;
  final Map<String, Set<String>> chunkRelays;
  final Set<String> relays;

  JsonObject toJson() => {
    'event': event.toJson(),
    'chunks': chunks.map((chunk) => chunk.toJson()).toList(),
    'refs': refs.map((ref) => ref.toJson()).toList(),
    'expires': expires,
    'frontier': frontier,
    'snapshot': snapshot,
    'acks': acks,
    'batches': [for (final batch in batches) batch.toJson()],
    'chunkRelays': chunkRelays.map(
      (id, relays) => MapEntry(id, relays.toList()),
    ),
    'relays': relays.toList(),
  };
}

final class _ChunkBatch {
  _ChunkBatch(this.ids, this.digest);
  factory _ChunkBatch.fromJson(Object? json) => switch (json) {
    [final List<Object?> ids, final String digest] => _ChunkBatch(
      ids.cast<String>(),
      digest,
    ),
    _ => throw const FormatException('Invalid local chunk batch'),
  };
  final List<String> ids;
  final String digest;

  List<Object> toJson() => [ids, digest];
}

final class _ChunkPlan {
  _ChunkPlan(this.body, this.batch, this.reuseIndex);
  final EncodedChunkBody body;
  final _ChunkBatch batch;
  final int? reuseIndex;
}

JsonObject _object(Object? value) => value as JsonObject? ?? const {};
List<Object?> _list(Object? value) => value as List<Object?>? ?? const [];
