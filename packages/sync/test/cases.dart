import 'dart:convert';
import 'dart:typed_data';

import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';
import 'package:sync/sync.dart';
import 'package:webcrypto/webcrypto.dart';

import 'doubles.dart';

typedef Case = (String, Future<void> Function());

final List<Case> syncCases = [
  ('AEAD and discovery tag known-answer vectors', _vectors),
  ('ciphertext, key, type, AAD, d and full hash fail closed', _authentication),
  ('4/16/24 KiB padding and history splitting are exact', _buckets),
  (
    'NIP-01 ACK ordering is per relay and failed retries reserve one event',
    _ordering,
  ),
  ('writer clock coalesces bursts and rotates on severe rollback', _clock),
  (
    'offline writer restart defers without changing its reservation',
    _offlineWriter,
  ),
  (
    'restart after a manifest ACK replays without duplicating peer expenses',
    _manifestAckReplay,
  ),
  (
    'completed EOSE without a manifest retires the old writer and deletes its events',
    _lostWriter,
  ),
  ('detachable wire values are filtered without losing cores', _openingWire),
  (
    'known cores reuse verification without trusting new wire bytes or openings',
    _knownCore,
  ),
  (
    'known peers are queried even when public discovery is flooded',
    _floodedDiscovery,
  ),
  ('manifest ACKs are bounded by peer activity and pubkey', _boundedAcks),
  (
    'appends reuse acknowledged chunks; voids only reseal affected batches',
    _stableChunks,
  ),
  (
    'retirement waits for each relay across a partial publish and restart',
    _perRelayRetirement,
  ),
  (
    'relay-supplied discovery tags are independently validated',
    _wrongDiscoveryTag,
  ),
  (
    'readers ignore timestamp ordering, sequence regressions and conflicts',
    _sequence,
  ),
  ('restored ledger clears cursors and retires the previous writer', _restore),
  (
    'startup detects a newer authenticated writer reservation',
    _startupRecovery,
  ),
  (
    'offline invite and three partially connected replicas converge',
    _convergence,
  ),
  (
    'optional invite claims are bound to exactly one genesis seat',
    _inviteClaims,
  ),
  ('live events keep cores but never disclose detachable openings', _live),
  (
    'backups and republished chunks never resurrect redacted openings',
    _redaction,
  ),
  ('backup frames authenticate order, length and key; imports merge', _backup),
];

Future<void> _manifestAckReplay() async {
  final root = genesis();
  final group = root.groupId;
  final relay = TestRelay('ack-replay');
  final row = sign(root, expense());
  final stop = StateError('Simulated stop before saving manifest relay');
  var injected = false;
  final store = SyncStore.memory(
    persist: (snapshot) async {
      final writer = jsonDecode(
        snapshot['writer/${group.toHex()}'] ?? '{}',
      ) as Map<String, dynamic>;
      if (writer['advertised'] case {'relays': [String()]} when !injected) {
        check(
          relay.accepted.any((e) => e.tag('d') == manifestDTag),
          'No manifest ACK before interruption',
        );
        final writes = jsonDecode(snapshot['local-writes/${group.toHex()}']!);
        check((writes['ids'] as List).isEmpty, 'ACK coverage not persisted');
        injected = true;
        throw stop;
      }
    },
  );
  final sender = await _Peer.open(root, [relay], store: store);
  final receiver = await _Peer.open(root, [relay]);
  try {
    await sender.repo.append(root);
    await sender.repo.append(row);
    await store.recordLocalWrite(sender.repo.instanceUuid, row);
    try {
      await sender.engine.publish();
      check(false, 'Writer did not stop at the relay save');
    } on StateError catch (error) {
      if (!identical(error, stop)) rethrow;
    }
    final saved = await store.readWriter(group);
    check(saved['advertised'] == null, 'Relay checkpoint was saved');
    check(
      ((saved['pending'] as Map)['relays'] as List).isEmpty,
      'The durable reservation must not include the relay',
    );
    final manifest = relay.accepted.singleWhere(
      (e) => e.tag('d') == manifestDTag,
    );
    await receiver.engine.pull();
    final before = await receiver.repo.project(group);
    check(before.expenses.length == 1, 'Peer did not receive the first bundle');

    await sender.restart(root);
    check(
      await sender.engine.publish() == PublishResult.advertised,
      'Restart did not finish advertising the pending manifest',
    );
    final replayed = relay.accepted.where((e) => e.tag('d') == manifestDTag);
    check(
      replayed.length == 2 &&
          replayed.every((event) => event.id == manifest.id),
      'Restart did not replay the exact manifest',
    );
    await receiver.engine.pull();
    final after = await receiver.repo.project(group);
    final balances = (await sender.repo.project(group)).netBalancesByPocket;
    check(after.expenses.length == 1, 'Replay duplicated the expense');
    check(
      (await receiver.repo.readOps(group)).length == 2,
      'Replay added a core',
    );
    for (final member in [alice, bob]) {
      check(
        after.netBalancesByPocket[Pocket.sats]?[member] ==
                balances[Pocket.sats]?[member] &&
            after.netBalancesByPocket[Pocket.sats]?[member] ==
                before.netBalancesByPocket[Pocket.sats]?[member],
        'Replay changed the peer balance',
      );
    }
  } finally {
    await receiver.close();
    await sender.close();
  }
}

Future<void> _floodedDiscovery() async {
  final root = genesis();
  final relay = TestRelay('flood');
  final reader = await _Peer.open(root, [relay]);
  final writer = await _Peer.open(root, [relay]);
  try {
    await writer.repo.append(root);
    await writer.engine.publish();
    await reader.engine.pull();
    check(
      (await reader.repo.readOps(root.groupId)).length == 1,
      'Peer not discovered',
    );
    relay.discoveryLimitFilled = true;
    writer.time++;
    await writer.repo.append(sign(root, expense()));
    await writer.engine.publish();
    await reader.engine.pull();
    check(
      (await reader.repo.readOps(root.groupId)).length == 2,
      'Known peer starved by discovery',
    );
  } finally {
    await reader.close();
    await writer.close();
  }
}

Future<void> _knownCore() async {
  final root = genesis();
  final opening = FieldOpening.fresh(
    fieldId: CommitmentFieldId.label,
    value: 'recovered label',
  );
  final op = sign(
    root,
    expense(commitment: await CommitmentManager.computeCommitmentHex(opening)),
  );
  final body = LedgerWireCodec.splitChunks([
    LedgerOpEntry(op, openings: {opening.fieldId: opening}),
  ]).single;
  final known = {op.opId: op};
  final decoded = LedgerWireCodec.decodeChunk(
    body.bytes,
    groupId: op.groupId,
    opIdsCount: 1,
    knownOps: known,
  ).single;
  check(
    identical(decoded.op, op),
    'Exact known core went through verification again',
  );
  check(
    decoded.openings[opening.fieldId]?.value == opening.value,
    'Local verification reuse dropped detachable openings',
  );
  final wire = LedgerWireCodec.encodeEntry(decoded);
  for (final index in [1, 2]) {
    final tampered = [...wire]..[index] = index == 1 ? 'aA' : '00' * 64;
    try {
      LedgerWireCodec.decodeEntry(tampered, op.groupId, knownOps: known);
      throw StateError('Known ID authenticated different wire bytes');
    } on FormatException {
      // The known ID alone must not bypass canonical or signature checks.
    }
  }
}

Future<SyncManifest> _manifestOf(NostrNip01Event event) async =>
    SyncManifest.decode(
      (await EnvelopeCodec(seed).open(
        event.envelope(),
        expectedType: SyncPayloadType.manifest,
        outerPubkeyHex: event.pubkey,
        kind: historyKind,
        dTag: manifestDTag,
      )).body,
    );

Future<void> _boundedAcks() async {
  final root = genesis();
  final relay = TestRelay('bounded-acks');
  final writer = await _Peer.open(root, [relay]);
  String key(int i) => i.toRadixString(16).padLeft(64, '0');
  try {
    await writer.store.observeLedger(writer.repo.instanceUuid);
    await writer.store.writeCursor(root.groupId, {
      'peers': {
        for (var i = 69; i >= 0; i--)
          key(i): {'seq': 1, 'frontier': 'ab' * 32, 'activeAt': i ~/ 10},
      },
    });
    await writer.repo.append(root);
    await writer.engine.publish();
    final manifest = await _manifestOf(relay.accepted.last);
    check(manifest.acknowledgements.length == 64, 'ACK cap was not applied');
    check(
      manifest.acknowledgements.keys.toSet().containsAll([
        for (var i = 0; i < 4; i++) key(i),
        for (var i = 10; i < 70; i++) key(i),
      ]),
      'Wrong peer order at ACK cutoff',
    );
  } finally {
    await writer.close();
  }
}

Future<void> _stableChunks() async {
  final root = genesis();
  final relay = TestRelay('stable');
  final writer = await _Peer.open(root, [relay]);
  List<ChunkRef> refs = [];
  Future<List<ChunkRef>> publish() async {
    await writer.engine.publish();
    return (await _manifestOf(
      relay.accepted.lastWhere((event) => event.tag('d') == manifestDTag),
    )).chunks;
  }

  try {
    final opening = FieldOpening.fresh(
      fieldId: CommitmentFieldId.label,
      value: 'label',
    );
    final op = sign(
      root,
      expense(
        commitment: await CommitmentManager.computeCommitmentHex(opening),
      ),
    );
    await writer.repo.append(root);
    final first = (await publish()).single;
    await writer.restart(root);
    writer.time++;
    await writer.repo.append(op, openings: {opening.fieldId: opening});
    refs = await publish();
    check(
      refs.length == 2 && refs[0].chunkDTag == first.chunkDTag,
      'Append replaced the prefix batch',
    );
    check(
      relay.attempts.where((e) => e.tag('d') == first.chunkDTag).length == 1,
      'Acknowledged prefix chunk was republished',
    );
    writer.time++;
    await writer.repo.append(
      sign(root, OpVoided(targetOpId: op.opId), parents: [op]),
    );
    final updated = await publish();
    check(
      updated.length == 3 &&
          updated[0].chunkDTag == first.chunkDTag &&
          updated[1].chunkDTag != refs[1].chunkDTag,
      'Void did not reseal only the affected batch',
    );
  } finally {
    await writer.close();
  }
}

Future<void> _perRelayRetirement() async {
  final root = genesis();
  final first = TestRelay('retire-first');
  final second = TestRelay('retire-second');
  final writer = await _Peer.open(root, [first, second]);
  try {
    await writer.repo.append(root);
    await writer.engine.publish();
    final oldPubkey = first.accepted.first.pubkey;
    writer.time -= 61;
    second.accept = (event) => event.tag('d') != manifestDTag;
    await writer.engine.publish();
    check(
      first.accepted.last.kind == 5 && first.accepted.last.pubkey == oldPubkey,
      'Did not retire after first relay accepted',
    );
    check(
      !second.attempts.any((event) => event.kind == 5),
      'Retired before second relay accepted',
    );
    await writer.restart(root);
    second.accept = (_) => true;
    await writer.engine.publish();
    final manifestIndex = second.accepted.indexWhere(
      (event) => event.tag('d') == manifestDTag && event.pubkey != oldPubkey,
    );
    final deletionIndex = second.accepted.indexWhere(
      (event) => event.kind == 5,
    );
    check(
      manifestIndex >= 0 && deletionIndex > manifestIndex,
      'Pending retirement was lost or premature',
    );
  } finally {
    await writer.close();
  }
}

Future<void> _inviteClaims() async {
  final root = genesis(inviteeReserved: true);
  final claim = fixtureScalar(4);
  final invite = GroupInvite(
    groupSecret32: seed,
    groupTitle: 'Group',
    members: [
      MemberCharterEntry(id: alice),
      MemberCharterEntry(id: bob, defaultWeight: 2),
    ],
    genesis: root,
    relays: [],
    targetMemberId: bob,
    slotClaimSecret32: claim,
  );
  final fragment = InviteFragmentCodec.encode(invite);
  final decoded = InviteFragmentCodec.decode(fragment);
  check(fragment.startsWith('#bagatelle=v2.'), 'New invite is not compact');
  check(
    decoded.groupId == root.groupId,
    'Compact transport changed the group ID',
  );
  check(
    encodeLowerHex(decoded.genesis.unsignedCoreBytes) ==
        encodeLowerHex(root.unsignedCoreBytes),
    'Compact transport changed signed genesis bytes',
  );
  check(decoded.targetMemberId == bob, 'Lost the invited seat');
  final recovered = decoded.takeSlotClaimSecret32()!;
  check(Bytes32(recovered) == Bytes32(claim), 'Lost the matching claim key');
  check(decoded.takeSlotClaimSecret32() == null, 'Handed off the claim twice');
  recovered.fillRange(0, recovered.length, 0);
  final original = invite.takeSlotClaimSecret32()!;
  original.fillRange(0, original.length, 0);
  final wire = [
    encodeBase64Url(seed),
    LedgerWireCodec.encodeEntry(LedgerOpEntry(root)),
    ['Group', null, null],
    <String>[],
  ];
  final key = encodeBase64Url(claim);
  for (final wrong in [
    [alice.value, key],
    [bob.value, encodeBase64Url(fixtureScalar(3))],
    [alice.value, encodeBase64Url(fixtureScalar(3))],
    [bob.value],
  ]) {
    final changed = encodeBase64Url(utf8.encode(jsonEncode([...wire, wrong])));
    try {
      InviteFragmentCodec.decode('#bagatelle=v1.$changed');
      throw StateError('Accepted a mismatched slot claim');
    } on FormatException {
      // The signing key must match the named non-creator genesis slot.
    }
  }
}

void check(bool valid, String message) {
  if (!valid) throw StateError(message);
}

Future<void> _authFailure(Future<Object?> Function() call) async {
  try {
    await call();
  } on SyncAuthException catch (error) {
    check(error.toString() == 'Sync authentication failed', 'Leaky error');
    return;
  }
  throw StateError('Expected a deterministic authentication failure');
}

Future<void> _vectors() async {
  // Independently generated with Node's HKDF-SHA256 and AES-256-GCM.
  const pub =
      'a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5';
  const d = 'chunk:ef86b68a880a895cea3e5317ae913ea0';
  const expected =
      'bb5a3e8b5ed36c3eac878ef2ba966c690eb0257ecdde51f23e818ee985fb924f';
  const wireAad =
      '000000156261676174656c6c652d656e76656c6f70652d7631'
      '0000001a686b64662d7368613235362b6165732d3235362d67636d2d7631'
      '000000086368756e6b2e763100000040'
      '6135613561356135613561356135613561356135613561356135613561356135'
      '6135613561356135613561356135613561356135613561356135613561356135'
      '000000040000757e000000266368756e6b3a6566383662363861383830613839'
      '35636561336535333137616539313365613000000000';
  final salt = Uint8List.fromList(List.generate(16, (i) => i + 16));
  final iv = Uint8List.fromList(List.generate(12, (i) => i + 32));
  check(chunkDTagFor(salt, iv) == d, 'Wrong non-circular chunk address');
  final aad = lengthPrefixedAAD(
    payloadType: SyncPayloadType.chunk,
    outerPubkeyHex: pub,
    kind: historyKind,
    dTag: d,
  );
  check(encodeLowerHex(aad) == wireAad, 'Wrong AAD framing');
  final key = await HkdfSecretKey.importRawKey(seed);
  final aes = await AesGcmSecretKey.importRawKey(
    await key.deriveBits(256, Hash.sha256, salt, [
      ...utf8.encode('bagatelle.aead.v1'),
      ...aad,
    ]),
  );
  final cipher = await aes.encryptBytes(
    Uint8List(4096)..setRange(0, 8, [1, 0, 0, 0, 3, 97, 98, 99]),
    iv,
    additionalData: aad,
    tagLength: 128,
  );
  final envelope = Uint8List.fromList([
    ...utf8.encode(envelopeVersion),
    ...salt,
    ...iv,
    ...cipher,
  ]);
  check(Bytes32.sha256(envelope).toHex() == expected, 'Wrong AEAD vector');
  check(
    utf8.decode(
          (await EnvelopeCodec(seed).open(
            envelope,
            expectedType: SyncPayloadType.chunk,
            outerPubkeyHex: pub,
            kind: historyKind,
            dTag: d,
            expectedChunkHashHex: expected,
          )).body,
        ) ==
        'abc',
    'Known vector did not open',
  );

  final keys = BagatelleKeyManager(InMemorySecretsStore());
  final context = utf8.encode(discoveryTagMessage);
  final tag = await keys.computeDiscoveryTag(seed, context);
  check(
    encodeLowerHex(tag) ==
        '6a5068bfbe27c01c740b32c2162d899abda87e781e2d6a63e952c243e54772fb',
    'Discovery HMAC changed',
  );
  check(
    await keys.verifyDiscoveryTag(seed, context, tag),
    'Wrong tag verification',
  );
  check(
    !await keys.verifyDiscoveryTag(seed, [...context, 0], tag),
    'Context collision',
  );
}

Future<void> _authentication() async {
  final codec = EnvelopeCodec(seed);
  final key = pubkey(3);
  final chunk = await codec.sealChunk(
    utf8.encode('private opening'),
    outerPubkeyHex: key,
  );
  Future<OpenedEnvelope> open({
    EnvelopeCodec? using,
    Uint8List? data,
    String? pub,
    String? d,
    String? hash,
  }) => (using ?? codec).open(
    data ?? chunk.envelope,
    expectedType: SyncPayloadType.chunk,
    outerPubkeyHex: pub ?? key,
    kind: historyKind,
    dTag: d ?? chunk.dTag,
    expectedChunkHashHex: hash ?? chunk.envelopeSha256Hex,
  );
  final corrupt = Uint8List.fromList(chunk.envelope);
  corrupt[corrupt.length - 1] ^= 1;
  await _authFailure(() => open(data: corrupt));
  await _authFailure(
    () => open(data: corrupt, hash: Bytes32.sha256(corrupt).toHex()),
  );
  await _authFailure(() => open(using: EnvelopeCodec(Uint8List(32))));
  await _authFailure(() => open(pub: pubkey(4)));
  await _authFailure(() => open(d: 'chunk:${'0' * 32}'));
  await _authFailure(
    () => open(data: Uint8List.fromList(chunk.envelope)..[0] = 1),
  );
  await _authFailure(
    () => codec.open(
      chunk.envelope,
      expectedType: SyncPayloadType.live,
      outerPubkeyHex: key,
      kind: liveKind,
    ),
  );
  final manifest = await codec.sealManifest(
    Uint8List(1),
    outerPubkeyHex: key,
    manifestSeq: 1,
  );
  ByteData.sublistView(manifest).setUint32(envelopeVersion.length + 28, 2);
  await _authFailure(
    () => codec.open(
      manifest,
      expectedType: SyncPayloadType.manifest,
      outerPubkeyHex: key,
      kind: historyKind,
      dTag: manifestDTag,
    ),
  );
}

Future<void> _buckets() async {
  final codec = EnvelopeCodec(seed);
  final key = pubkey(3);
  for (final (input, tier) in [
    (0, 4096),
    (4091, 4096),
    (4092, 16384),
    (16379, 16384),
    (16380, 24576),
    (24571, 24576),
  ]) {
    final chunk = await codec.sealChunk(Uint8List(input), outerPubkeyHex: key);
    final opened = await codec.open(
      chunk.envelope,
      expectedType: SyncPayloadType.chunk,
      outerPubkeyHex: key,
      kind: historyKind,
      dTag: chunk.dTag,
      expectedChunkHashHex: chunk.envelopeSha256Hex,
    );
    check(
      opened.bucketSize == tier && opened.body.length == input,
      'Incorrect bucket',
    );
    check(
      chunk.envelope.length == envelopeVersion.length + 28 + 16 + tier,
      'Wire length mismatch',
    );
  }
  final root = genesis();
  final entries = List.generate(
    42,
    (i) => LedgerOpEntry(sign(root, expense(amount: i + 1))),
  );
  final chunks = LedgerWireCodec.splitChunks(entries);
  check(chunks.length > 1, 'Oversized history was not split');
  final roundTrip = [
    for (final chunk in chunks)
      ...LedgerWireCodec.decodeChunk(
        chunk.bytes,
        groupId: root.groupId,
        opIdsCount: chunk.opIdsCount,
      ),
  ];
  check(
    roundTrip.length == entries.length &&
        roundTrip.last.op.opId == entries.last.op.opId,
    'Lost ops across chunks',
  );
  final first = await codec.sealLive(utf8.encode('same'), outerPubkeyHex: key);
  final second = await codec.sealLive(utf8.encode('same'), outerPubkeyHex: key);
  check(
    encodeLowerHex(first.sublist(21, 49)) !=
        encodeLowerHex(second.sublist(21, 49)),
    'Nonce reused',
  );
}

Future<void> _ordering() async {
  final root = genesis();
  final one = TestRelay('one')..accept = (e) => e.tag('d') != manifestDTag;
  final two = TestRelay('two')..accept = (e) => e.tag('d') == manifestDTag;
  final peer = await _Peer.open(root, [one, two]);
  try {
    await peer.repo.append(root);
    check(
      await peer.engine.publish() == PublishResult.noRelayAccepted,
      'Manifest accepted before all chunks',
    );
    check(
      two.attempts.every((e) => e.tag('d') != manifestDTag),
      'Leaked manifest to a relay without its chunks',
    );
    final first = one.attempts.singleWhere((e) => e.tag('d') == manifestDTag);
    check(
      one.attempts.first.tag('d')!.startsWith('chunk:'),
      'Missing initial chunk',
    );
    check(
      (await peer.store.readWriter(root.groupId))['seq'] == 1,
      'Missing reservation',
    );
    await peer.restart(root);
    one.accept = (_) => true;
    check(
      await peer.engine.publish() == PublishResult.advertised,
      'Retry failed',
    );
    check(one.attempts.last.id == first.id, 'Retry changed reserved manifest');
    check(
      await peer.engine.durability() == DurabilityState.savedLocally,
      'One OK was enough to claim relayed',
    );
    two.accept = (_) => true;
    await peer.engine.publish();
    check(
      two.accepted.last.id == first.id,
      'Second relay did not receive exact reserved manifest',
    );
    check(
      await peer.engine.durability() == DurabilityState.relayed,
      'Two genuine relay OKs missing',
    );
  } finally {
    await peer.close();
  }
}

Future<void> _clock() async {
  final root = genesis();
  final relay = TestRelay('clock');
  final peer = await _Peer.open(root, [relay], jitter: 2);
  try {
    await peer.repo.append(root);
    final base = peer.time;
    for (var i = 0; i < 3; i++) {
      if (i > 0) await peer.repo.append(sign(root, expense(amount: i)));
      await peer.engine.publish();
    }
    final sent = relay.accepted
        .where((e) => e.tag('d') == manifestDTag)
        .toList();
    check(
      sent.map((e) => e.createdAt - base).join(',') == '-2,-1,0',
      'Clock not monotonic',
    );
    final oldPub = sent.last.pubkey;
    await peer.repo.append(sign(root, expense(amount: 14)));
    check(
      await peer.engine.publish() == PublishResult.deferred,
      'Future time was published',
    );
    peer.time -= 60;
    check(
      await peer.engine.publish() == PublishResult.deferred,
      'Rotated at the short rollback boundary',
    );
    peer.time--;
    await peer.engine.publish();
    final rotated = relay.accepted.lastWhere(
      (event) => event.tag('d') == manifestDTag,
    );
    check(
      rotated.pubkey != oldPub && rotated.createdAt <= peer.time,
      'Rotation time or key is invalid',
    );
    check(
      (await peer.store.readWriter(root.groupId))['seq'] == 1,
      'Rotation did not reset sequence',
    );
    final oldEvents = relay.accepted.where(
      (e) => e.pubkey == oldPub && e.kind == historyKind,
    );
    final targets = relay.accepted
        .where((e) => e.pubkey == oldPub && e.kind == 5)
        .expand((e) => e.tags)
        .where((tag) => tag.first == 'e')
        .map((tag) => tag[1])
        .toSet();
    check(
      targets.contains(sent.last.id) &&
          oldEvents
              .where((event) => targets.contains(event.id))
              .any((event) => event.tag('d')?.startsWith('chunk:') ?? false),
      'Clock rollback did not delete old manifest and chunk with the old signer',
    );
  } finally {
    await peer.close();
  }
}

Future<void> _offlineWriter() async {
  final root = genesis();
  final relay = TestRelay('offline-writer');
  final peer = await _Peer.open(root, [relay]);
  try {
    await peer.repo.append(root);
    await peer.engine.publish();
    final writer = await peer.store.readWriter(root.groupId);
    final keys = BagatelleKeyManager(peer.secrets);
    final old = await keys.getOrCreateOuterNostrKeypair(root.groupId);
    await peer.restart(root);
    relay.disconnectBeforeEose = true;
    final outcome = await peer.engine.publish();
    final kept = await keys.getOrCreateOuterNostrKeypair(root.groupId);
    check(
      encodeLowerHex(kept.xOnlyPubkey32) == encodeLowerHex(old.xOnlyPubkey32),
      'Transport failure rotated the writer',
    );
    check(
      jsonEncode(await peer.store.readWriter(root.groupId)) ==
          jsonEncode(writer),
      'Transport failure replaced the writer reservation',
    );
    check(
      outcome == PublishResult.deferred,
      'Offline reconciliation was not deferred',
    );
    relay.disconnectBeforeEose = false;
    check(
      await peer.engine.publish() == PublishResult.unchanged,
      'Writer did not reconcile when the relay recovered',
    );
  } finally {
    await peer.close();
  }
}

Future<void> _lostWriter() async {
  final root = genesis();
  final relay = TestRelay('lost-writer');
  final peer = await _Peer.open(root, [relay]);
  try {
    await peer.repo.append(root);
    await peer.engine.publish();
    final oldEvents = relay.accepted.toList();
    final oldPubkey = oldEvents.first.pubkey;
    relay
      ..events.clear()
      ..accepted.clear();
    await peer.restart(root);
    relay.accept = (event) => event.tag('d') != manifestDTag;
    check(
      await peer.engine.publish() == PublishResult.noRelayAccepted,
      'Rejected replacement was advertised',
    );
    check(
      !relay.attempts.any((event) => event.kind == 5),
      'Retired events were deleted before replacement was accepted',
    );
    await peer.restart(root);
    relay.accept = (_) => true;
    check(
      await peer.engine.publish() == PublishResult.advertised,
      'Replacement writer not advertised',
    );
    final deletion = relay.accepted
        .where((event) => event.kind == 5)
        .singleOrNull;
    check(
      deletion != null && deletion.pubkey == oldPubkey,
      'Missing deletion signed by outgoing key',
    );
    final ids = deletion!.tags
        .where((tag) => tag.first == 'e')
        .map((tag) => tag[1])
        .toSet();
    check(
      ids.containsAll(oldEvents.map((event) => event.id)),
      'Deletion omitted old manifest or chunks',
    );
    check(
      relay.accepted.indexOf(deletion) >
          relay.accepted.indexWhere((event) => event.tag('d') == manifestDTag),
      'Old events were retired before replacement manifest acceptance',
    );
    check(
      relay.accepted.any(
        (event) => event.kind == historyKind && event.pubkey != oldPubkey,
      ),
      'Completed empty EOSE did not retire the old key',
    );
  } finally {
    await peer.close();
  }
}

Future<void> _openingWire() async {
  final root = genesis();
  const label = CommitmentFieldId.label;
  const external = CommitmentFieldId.externalRef;
  final valid = FieldOpening(
    fieldId: external,
    salt32: Uint8List(32),
    value: 'é' * 128,
  );
  final salt = '00' * 32;
  for (final value in [
    '${'é' * 128}!',
    'x' * 26000,
    'private: LIGHTNING:LNTB25U1QQQQQQQQQ',
  ]) {
    final entry = LedgerOpEntry(root, openings: {external: valid});
    final raw = LedgerWireCodec.encodeEntry(entry);
    (raw.last as Map<String, Object>)[label.wireId.toString()] = [salt, value];
    final decoded = LedgerWireCodec.decodeChunk(
      utf8.encode(jsonEncode([raw])),
      groupId: root.groupId,
      opIdsCount: 1,
    ).single;
    check(decoded.op.opId == root.opId, 'Invalid opening discarded the core');
    check(
      !decoded.openings.containsKey(label) &&
          decoded.openings[external]?.value == valid.value,
      'Unsafe opening was not individually removed',
    );
    final republished = LedgerWireCodec.splitChunks([decoded]).single;
    check(
      !utf8.decode(republished.bytes).contains(value),
      'Unsafe opening entered an outgoing chunk',
    );
  }
}

Future<void> _wrongDiscoveryTag() async {
  final root = genesis();
  final relay = TestRelay('wrong-tag')..ignoreTagFilter = true;
  final peer = await _Peer.open(root, [relay]);
  final pair = await BagatelleKeyManager(InMemorySecretsStore())
      .getOrCreateOuterNostrKeypair(root.groupId);
  final tab = sign(root, expense());
  try {
    await _injectHistory(
      relay,
      pair,
      [LedgerOpEntry(root), LedgerOpEntry(tab)],
      seq: 1,
      time: peer.time,
      manifestTag: 'ff' * 32,
    );
    await peer.engine.pull();
    check(
      (await peer.repo.readOps(root.groupId)).isEmpty,
      'Manifest with wrong discovery tag was accepted',
    );
    relay.events.clear();
    await _injectHistory(
      relay,
      pair,
      [LedgerOpEntry(root), LedgerOpEntry(tab)],
      seq: 2,
      time: peer.time,
      chunkTag: 'f',
    );
    await peer.engine.pull();
    check(
      (await peer.repo.readOps(root.groupId)).isEmpty,
      'Chunk with malformed discovery tag was accepted',
    );
    await _injectHistory(
      relay,
      pair,
      [LedgerOpEntry(root), LedgerOpEntry(tab)],
      seq: 3,
      time: peer.time,
    );
    await peer.engine.pull();
    check(
      (await peer.repo.readOps(root.groupId)).length == 2,
      'Valid discovery tags were rejected',
    );
  } finally {
    await peer.close();
  }
}

Future<void> _sequence() async {
  final root = genesis();
  final relay = TestRelay('seq');
  final reader = await _Peer.open(root, [relay]);
  final keys = BagatelleKeyManager(InMemorySecretsStore());
  final pair = await keys.getOrCreateOuterNostrKeypair(root.groupId);
  final received = sign(root, expense(amount: 31));
  final rollback = sign(root, expense(amount: 32));
  try {
    await _injectHistory(
      relay,
      pair,
      [LedgerOpEntry(rollback)],
      seq: 1,
      time: 1000,
    );
    final high = await _injectHistory(
      relay,
      pair,
      [LedgerOpEntry(root), LedgerOpEntry(received)],
      seq: 2,
      time: 900,
    );
    await reader.engine.pull();
    check(
      (await reader.repo.readOps(root.groupId)).length == 2,
      'Used outer timestamps as manifest order',
    );
    relay.events.remove(high.id);
    await reader.engine.pull();
    check(
      (await reader.repo.readOps(root.groupId)).length == 2,
      'Applied a regression',
    );
    await _injectHistory(
      relay,
      pair,
      [LedgerOpEntry(rollback)],
      seq: 2,
      time: 1100,
    );
    await reader.engine.pull();
    check(
      (await reader.repo.readOps(root.groupId)).length == 2,
      'Applied conflicting same-sequence event',
    );
    final wrongHash = await _injectHistory(
      relay,
      pair,
      [LedgerOpEntry(rollback)],
      seq: 3,
      time: 900,
      wrongHash: true,
    );
    await reader.engine.pull();
    check(
      (await reader.repo.readOps(root.groupId)).length == 2,
      'Accepted wrong envelope hash',
    );
    relay.events.remove(wrongHash.id);
    await _injectHistory(
      relay,
      pair,
      [LedgerOpEntry(rollback)],
      seq: 4,
      time: 800,
    );
    await reader.engine.pull();
    check(
      (await reader.repo.readOps(root.groupId)).length == 3,
      'Could not recover at higher sequence',
    );
  } finally {
    await reader.close();
  }
}

Future<void> _restore() async {
  final root = genesis();
  final relay = TestRelay('restore');
  final original = await _Peer.open(root, [relay]);
  try {
    await original.repo.append(root);
    await original.engine.publish();
    final pub = relay.accepted.last.pubkey;
    await original.store.writeCursor(root.groupId, {'backup': 'stale'});
    await original.engine.close();
    final newDb = await openTestLedger();
    final replacement = LedgerRepository(newDb);
    final engine = GroupSyncEngine(
      groupId: root.groupId,
      groupSecret32: seed,
      ledger: RepositorySyncLedger(replacement),
      store: original.store,
      secretsStore: original.secrets,
      relays: original.connections,
      nowSec: () => original.time,
    );
    try {
      check(
        !await engine.backupCoversCurrentLedger(),
        'Stale backup cursor survived restore',
      );
      check(
        (await original.store.readWriter(root.groupId))['seq'] == 1,
        'UUID guard reset the original reservation',
      );
      await replacement.append(root);
      await engine.publish();
      check(
        relay.accepted
                .lastWhere((event) => event.tag('d') == manifestDTag)
                .pubkey !=
            pub,
        'Restored ledger reused old writer',
      );
    } finally {
      await engine.close();
      await newDb.close();
    }
  } finally {
    await original.close();
  }
}

Future<void> _startupRecovery() async {
  final root = genesis();
  final relay = TestRelay('resume');
  final peer = await _Peer.open(root, [relay]);
  try {
    await peer.repo.append(root);
    await peer.engine.publish();
    final current = relay.accepted.last;
    final pair = await BagatelleKeyManager(peer.secrets)
        .getOrCreateOuterNostrKeypair(root.groupId);
    await _injectHistory(
      relay,
      pair,
      [LedgerOpEntry(root)],
      seq: 4,
      time: current.createdAt + 1,
    );
    await peer.restart(root);
    await peer.engine.publish();
    final replacement = relay.accepted.lastWhere(
      (event) => event.tag('d') == manifestDTag,
    );
    check(
      replacement.pubkey != current.pubkey,
      'Restored writer overwrote a newer relay manifest',
    );
    check(
      (await peer.store.readWriter(root.groupId))['seq'] == 1,
      'Retired writer sequence was reused',
    );
  } finally {
    await peer.close();
  }
}

Future<void> _convergence() async {
  final root = genesis();
  final alpha = TestRelay('alpha');
  final middle = TestRelay('middle');
  final omega = TestRelay('omega');
  final a = await _Peer.open(root, [alpha, middle]);
  final b = await _Peer.open(root, [middle, omega]);
  final web = await _Peer.open(root, [alpha, middle, omega], temporary: true);
  try {
    final aExpense = sign(root, expense());
    final bExpense = sign(root, expense(amount: 30, payer: bob), author: 4);
    await a.repo.merge([LedgerOpEntry(root), LedgerOpEntry(aExpense)]);
    await b.repo.merge([LedgerOpEntry(root), LedgerOpEntry(bExpense)]);
    check(
      await a.engine.durability() == DurabilityState.savedLocally,
      'Offline state overclaims durability',
    );
    await a.engine.publish();
    check(
      await a.engine.durability() == DurabilityState.relayed,
      'Lost the two-relay state',
    );
    await b.engine.publish();
    final fragment = InviteFragmentCodec.encode(
      GroupInvite(
        groupSecret32: seed,
        groupTitle: 'Weekend à Paris',
        members: [
          MemberCharterEntry(id: alice, localDisplayName: 'Alice'),
          MemberCharterEntry(
            id: bob,
            localDisplayName: 'Bob',
            defaultWeight: 2,
          ),
        ],
        genesis: root,
        relays: [alpha.uri, middle.uri, omega.uri],
      ),
    );
    final invite = InviteFragmentCodec.decode(fragment);
    await invite.join(web.repo, BagatelleKeyManager(web.secrets));
    check(
      (await web.repo.project(root.groupId)).genesis?.opId == root.opId,
      'Invite lacked offline genesis',
    );
    check(
      (await web.repo.readLocalGroup(root.groupId))?.localTitle ==
          'Weekend à Paris',
      'Invite lost local title',
    );
    check(
      await web.engine.durability() == DurabilityState.temporaryBrowserSession,
      'Browser overclaims persistence',
    );
    await web.engine.pull();
    check(
      (await web.repo.project(root.groupId))
              .netBalancesByPocket[Pocket.sats]?[alice] ==
          BigInt.from(70),
      'Fresh peer did not recover both offline expenses',
    );
    final evidence = WireLightningEvidence(
      paymentHash: Bytes32.sha256(Uint8List(32)).toHex(),
      preimage: '00' * 32,
      amountMsat: BigInt.from(20000),
    );
    SignedLedgerOp settlement(String id) => sign(
      root,
      SettlementRecorded(
        settlementId: id * 16,
        payerId: bob,
        payeeId: alice,
        pocket: Pocket.sats,
        amountDischarged: BigInt.from(20),
        evidence: evidence,
      ),
      minute: 102,
      author: 4,
      parents: [aExpense, bExpense],
    );
    await web.repo.append(settlement('ab'));
    await web.repo.append(settlement('cd'));
    await web.engine.publish();
    await a.engine.pull();
    await b.engine.pull();
    check(
      await a.engine.durability() == DurabilityState.syncedWithPeers,
      'Peer ACK did not advance durability',
    );
    for (final peer in [a, b, web]) {
      final projection = await peer.repo.project(root.groupId);
      check(
        projection.netBalancesByPocket[Pocket.sats]?[alice] == BigInt.from(50),
        'Wrong final balance or duplicate posting',
      );
      check(
        (projection.settlements.values.single.record.evidence!
                as WireLightningEvidence)
            .hasMatchingPreimage,
        'Lightning proof was lost',
      );
      check(
        (await peer.repo.readOps(root.groupId)).length == 5,
        'Operation union did not converge',
      );
    }
  } finally {
    await a.close();
    await b.close();
    await web.close();
  }
}

Future<void> _redaction() async {
  final root = genesis();
  final relay = TestRelay('redaction');
  final a = await _Peer.open(root, [relay]);
  final b = await _Peer.open(root, [relay]);
  final backup = BagatelleBackupCodec(seed);
  try {
    final label = FieldOpening.fresh(
      fieldId: CommitmentFieldId.label,
      value: 'private label',
    );
    final chain = FieldOpening.fresh(
      fieldId: CommitmentFieldId.onChainRef,
      value: '${'ab' * 32}:1',
    );
    final target = sign(
      root,
      expense(
        commitment: await CommitmentManager.computeCommitmentHex(label),
        evidence: CommittedRefEvidence(
          fieldId: chain.fieldId,
          commitmentHex: await CommitmentManager.computeCommitmentHex(chain),
          network: BitcoinNetwork.mainnet,
          vout: 1,
        ),
      ),
    );
    final original = LedgerOpEntry(
      target,
      openings: {label.fieldId: label, chain.fieldId: chain},
    );
    final alias = FieldOpening.fresh(
      fieldId: CommitmentFieldId.memberAlias,
      value: 'private alias',
    );
    final rename = sign(
      root,
      MemberUpserted(
        member: LedgerMemberSpec(
          id: bob,
          defaultWeight: 2,
          authorXOnlyPubkeyHex: pubkey(4),
        ),
        aliasCommitmentHex: await CommitmentManager.computeCommitmentHex(alias),
      ),
    );
    final originalAlias = LedgerOpEntry(
      rename,
      openings: {alias.fieldId: alias},
    );
    await a.repo.merge([LedgerOpEntry(root), original, originalAlias]);
    final oldBackup = await backup.export(a.repo, root.groupId);
    await a.engine.noteBackupExported(oldBackup.frontier);
    check(
      await a.engine.durability() == DurabilityState.backupExported,
      'Backup state missing',
    );
    await a.engine.publish();
    final old = relay.accepted.first;
    await b.engine.pull();
    check(
      (await b.repo.readOps(root.groupId))
              .singleWhere((row) => row.op.opId == target.opId)
              .openings
              .length ==
          2,
      'Proof fixture never received openings',
    );
    check(
      (await b.repo.readOps(root.groupId))
              .singleWhere((row) => row.op.opId == rename.opId)
              .openings[alias.fieldId]
              ?.value ==
          alias.value,
      'Alias fixture never received its opening',
    );
    final redact = sign(
      root,
      EvidenceRedacted(targetOpId: target.opId, fieldId: label.fieldId),
      minute: 103,
      parents: [target],
    );
    final voided = sign(
      root,
      OpVoided(targetOpId: target.opId),
      minute: 104,
      parents: [redact],
    );
    final redactAlias = sign(
      root,
      EvidenceRedacted(targetOpId: rename.opId, fieldId: alias.fieldId),
      minute: 104,
      author: 4,
      parents: [rename],
    );
    await a.repo.merge([
      LedgerOpEntry(redact),
      LedgerOpEntry(voided),
      LedgerOpEntry(redactAlias),
    ]);
    check(
      await a.engine.publish() == PublishResult.deferred,
      'Same-second redaction bypassed the clock floor',
    );
    a.time++;
    check(
      await a.engine.publish() == PublishResult.advertised,
      'Redaction replacement was not advertised',
    );
    final deletion = relay.accepted.last;
    check(
      deletion.kind == 5 &&
          deletion.pubkey == old.pubkey &&
          deletion.tags.single[1] == old.id,
      'Cleanup did not target only own superseded chunk',
    );
    await b.engine.pull();
    final other = await BagatelleKeyManager(InMemorySecretsStore())
        .getOrCreateOuterNostrKeypair(root.groupId);
    await _injectHistory(
      relay,
      other,
      [original, originalAlias],
      seq: 1,
      time: 1000,
    );
    await b.engine.pull();
    check(
      (await b.repo.readOps(root.groupId))
          .singleWhere((row) => row.op.opId == rename.opId)
          .openings
          .isEmpty,
      'Replayed chunk resurrected the alias opening',
    );
    await backup.importAndMerge(
      oldBackup.bytes,
      groupId: root.groupId,
      ledger: b.repo,
    );
    final rows = await b.repo.readOps(root.groupId);
    check(
      rows.singleWhere((row) => row.op.opId == target.opId).openings.isEmpty,
      'Replayed chunk or backup resurrected private bytes',
    );
    check(
      rows.singleWhere((row) => row.op.opId == rename.opId).openings.isEmpty,
      'Old backup resurrected the alias opening',
    );
    check(rows.length == 6, 'Import dropped redaction history');
    check(
      !await a.engine.backupCoversCurrentLedger(),
      'Old backup covers changed frontier',
    );
  } finally {
    await a.close();
    await b.close();
  }
}

Future<void> _live() async {
  final root = genesis();
  final relay = TestRelay('live');
  final a = await _Peer.open(root, [relay]);
  final b = await _Peer.open(root, [relay]);
  try {
    final opening = FieldOpening.fresh(
      fieldId: CommitmentFieldId.label,
      value: 'local label',
    );
    final op = sign(
      root,
      expense(
        commitment: await CommitmentManager.computeCommitmentHex(opening),
      ),
    );
    await a.repo.append(op, openings: {opening.fieldId: opening});
    final received = b.engine.watchLive(b.connections.single).first;
    await relay.liveSubscribed.future;
    await a.engine.broadcastLive(op);
    await received;
    final event = relay.accepted.single;
    check(
      event.kind == liveKind && event.tags.length == 1,
      'Live metadata is not minimal',
    );
    final openingFree = await EnvelopeCodec(seed).open(
      event.envelope(),
      expectedType: SyncPayloadType.live,
      outerPubkeyHex: event.pubkey,
      kind: event.kind,
    );
    check(
      openingFree.bucketSize == 4096,
      'Live payload bypassed 4 KiB padding',
    );
    check(
      (await b.repo.readOps(root.groupId)).single.openings.isEmpty,
      'Live event leaked an opening',
    );
    await b.engine.publish();
    check(
      relay.accepted
          .where((event) => event.tag('d')?.startsWith('chunk:') ?? false)
          .isEmpty,
      'Received live operation was echoed',
    );
    b.time++;
    await b.engine.refreshRetention();
    check(
      relay.accepted.any(
        (event) => event.tag('d')?.startsWith('chunk:') ?? false,
      ),
      'Explicit retention refresh did not carry the received operation',
    );
  } finally {
    await a.close();
    await b.close();
  }
}

Future<void> _backup() async {
  final root = genesis();
  final original = await openTestLedger();
  final restored = await openTestLedger();
  try {
    final a = LedgerRepository(original);
    final b = LedgerRepository(restored);
    final backup = BagatelleBackupCodec(seed);
    await a.saveLocalGroup(
      LocalLedgerGroup(
        groupId: root.groupId,
        localTitle: 'Private trip',
        charterJson: '{}',
        localPrivateRefsJson: jsonEncode({'large': 'a' * 26000}),
        createdAtUtcMinute: root.hlc.physicalUtcMinute,
      ),
    );
    final shared = sign(root, expense(amount: 11));
    final concurrent = sign(root, expense(amount: 12));
    await a.merge([LedgerOpEntry(root), LedgerOpEntry(shared)]);
    await b.merge([LedgerOpEntry(root), LedgerOpEntry(concurrent)]);
    final snapshot = await backup.export(a, root.groupId);
    final second = await backup.export(a, root.groupId);
    check(
      snapshot.frontier == second.frontier &&
          encodeLowerHex(snapshot.bytes) != encodeLowerHex(second.bytes),
      'Backup encryption reused nonce',
    );
    Future<void> import(Uint8List bytes) =>
        backup.importAndMerge(bytes, groupId: root.groupId, ledger: b);
    await _authFailure(
      () => import(snapshot.bytes.sublist(0, snapshot.bytes.length - 1)),
    );
    await _authFailure(
      () =>
          BagatelleBackupCodec(Uint8List(32))
              .importAndMerge(snapshot.bytes, groupId: root.groupId, ledger: b),
    );
    final offset = 'bagatelle-backup-v1'.length + 20;
    final firstLength = ByteData.sublistView(snapshot.bytes).getUint32(offset);
    final next = offset + 4 + firstLength;
    await _authFailure(
      () => import(
        Uint8List.fromList([
          ...snapshot.bytes.take(offset),
          ...snapshot.bytes.skip(next),
          ...snapshot.bytes.sublist(offset, next),
        ]),
      ),
    );
    check(
      (await b.readOps(root.groupId)).length == 2,
      'Failed decrypt mutated ledger',
    );
    await import(snapshot.bytes);
    await import(snapshot.bytes);
    check(
      (await b.readOps(root.groupId)).length == 3,
      'Backups did not merge idempotently',
    );
    check(
      (await b.readLocalGroup(root.groupId))?.localTitle == 'Private trip',
      'Lost private charter',
    );
  } finally {
    await original.close();
    await restored.close();
  }
}

Future<NostrNip01Event> _injectHistory(
  TestRelay relay,
  Secp256k1Keypair key,
  List<LedgerOpEntry> entries, {
  required int seq,
  required int time,
  bool wrongHash = false,
  String? manifestTag,
  String? chunkTag,
}) async {
  final pub = encodeLowerHex(key.xOnlyPubkey32);
  final codec = EnvelopeCodec(seed);
  final tag = encodeLowerHex(
    await BagatelleKeyManager(InMemorySecretsStore())
        .computeDiscoveryTag(seed, utf8.encode(discoveryTagMessage)),
  );
  NostrNip01Event signHistory(String d, Uint8List bytes, String? overrideTag) =>
      NostrNip01Event.sign(
        keypair: key,
        createdAt: time,
        kind: historyKind,
        tags: [
          ['d', d],
          ['t', overrideTag ?? tag],
        ],
        content: base64Encode(bytes),
      );
  final body = LedgerWireCodec.splitChunks(entries).single;
  final sealed = await codec.sealChunk(body.bytes, outerPubkeyHex: pub);
  final chunk = signHistory(sealed.dTag, sealed.envelope, chunkTag);
  relay.events[chunk.id] = chunk;
  final manifest = SyncManifest(
    groupId: entries.first.op.groupId,
    chunks: [
      ChunkRef(
        chunkDTag: sealed.dTag,
        fullEnvelopeSha256Hex: wrongHash ? '12' * 32 : sealed.envelopeSha256Hex,
        opIdsCount: body.opIdsCount,
      ),
    ],
  );
  final event = signHistory(
    manifestDTag,
    await codec.sealManifest(
      manifest.encode(),
      outerPubkeyHex: pub,
      manifestSeq: seq,
    ),
    manifestTag,
  );
  relay.events[event.id] = event;
  return event;
}

final class _Peer {
  _Peer(this.secrets, this.db, this.connections, this.store);
  final SecretsStore secrets;
  final LedgerDatabase db;
  final List<RelayConnection> connections;
  late final repo = LedgerRepository(db);
  final SyncStore store;
  late GroupSyncEngine engine;
  int time = 1798171200;

  static Future<_Peer> open(
    SignedLedgerOp root,
    List<TestRelay> relays, {
    bool temporary = false,
    int jitter = 0,
    SyncStore? store,
  }) async {
    final peer = _Peer(
      temporary ? InMemorySecretsStore() : PersistentTestSecrets(),
      await openTestLedger(),
      relays.map((relay) => relay.connect()).toList(),
      store ?? SyncStore.memory(),
    );
    peer._start(root, jitter);
    return peer;
  }

  Future<void> restart(SignedLedgerOp root) async {
    await engine.close();
    _start(root, 0);
  }

  void _start(SignedLedgerOp root, int jitter) {
    engine = GroupSyncEngine(
      groupId: root.groupId,
      groupSecret32: seed,
      ledger: RepositorySyncLedger(repo),
      store: store,
      secretsStore: secrets,
      relays: connections,
      nowSec: () => time,
      randomBelow: (_) => jitter,
    );
  }

  Future<void> close() async {
    await engine.close();
    for (final relay in connections) {
      relay.close();
    }
    await store.close();
    await db.close();
    secrets.close();
  }
}
