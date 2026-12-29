import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:group/group.dart';
import 'package:group/src/tricount_import.dart';
import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';
import 'package:sync/sync.dart';

import '../features/group/test/tricount_fixture.dart';
import '../packages/tricount/test/fixtures.dart' as source;

final _creator = MemberId('m0');
final _guest = MemberId('m1');
final _euros = Pocket.fiat(Currency.eur);

void main() {
  test('a receiving device stays responsive while ingesting and reopening a 220-row journal', () async {
    final root = await Directory.systemTemp.createTemp('tricount-large-relay-');
    addTearDown(() => root.delete(recursive: true));
    final relay = await _LoopbackRelay.start(root);
    addTearDown(relay.close);
    SecurityContext.defaultContext.setTrustedCertificates(relay.certificate);
    final sender = await _openDevice(
      root,
      'large-importer',
      defaultRelays: [relay.url],
    );
    final receiver = await _openDevice(root, 'large-peer');
    final batch = await sender.importTricount(
      await tricountFixture(
        rows: 220,
        members: 12,
        everyone: true,
        amount: '120',
      ),
      '0',
      cancellation: TricountImportCancellation(),
      onCommit: () {},
    );
    final group = batch.group;
    final hidden = (await sender.project(group)).expenses.first.effectiveOpId;
    await sender.append(
      group,
      EvidenceRedacted(targetOpId: hidden, fieldId: CommitmentFieldId.label),
    );
    expect(await _sync(sender, group), PublishResult.advertised);
    await receiver.join((await sender.inviteLink(group)).toString());
    final receiveGap = await _timerGap(() async {
      expect(await _sync(receiver, group), PublishResult.advertised);
    });
    final key = (await receiver.keys.getOrCreateDatabaseKey(
      DatabaseSlot.ledger,
    )).copyBytes();
    final cold = LedgerRepository(
      await LedgerDatabase.openNative(
        '${root.path}/large-peer/ledger.sqlite',
        key,
      ),
    );
    key.fillRange(0, key.length, 0);
    addTearDown(cold.close);
    final reopenGap = await _timerGap(() async {
      final rows = await cold.readOps(group);
      expect(rows, hasLength(222));
      final redacted = rows.singleWhere((row) => row.op.opId == hidden);
      expect(redacted.redactedMask, isNot(0));
      expect(redacted.openings, isNot(contains(CommitmentFieldId.label)));
    });
    // ignore: avoid_print
    print(
      'Receiver 10ms timer: ingest max=${receiveGap}ms, cold read max=${reopenGap}ms',
    );
    expect(receiveGap, lessThan(800));
    expect(reopenGap, lessThan(500));
    expect(
      (await receiver.project(group)).netBalancesByPocket,
      (await sender.project(group)).netBalancesByPocket,
    );
  }, timeout: const Timeout(Duration(minutes: 3)));
  test('a new Tricount publishes once through pending sync and a peer receives all rows', () async {
    final root = await Directory.systemTemp.createTemp('tricount-relay-');
    addTearDown(() => root.delete(recursive: true));
    final relay = await _LoopbackRelay.start(root);
    addTearDown(relay.close);
    SecurityContext.defaultContext.setTrustedCertificates(relay.certificate);
    final sender = await _openDevice(
      root,
      'importer',
      defaultRelays: [relay.url],
      debounce: const Duration(milliseconds: 100),
    );
    final receiver = await _openDevice(root, 'peer');
    final preview = await source.fetchCapabilityEchoFixture();
    final result = await sender.importTricount(
      preview,
      '11',
      cancellation: TricountImportCancellation(),
      onCommit: () {},
    );
    final group = result.group;
    for (var i = 0; i < 100; i++) {
      if (await sender.shareState(group) ==
          GroupShareState.noUnsharedLocalWrites) {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(
      await sender.shareState(group),
      GroupShareState.noUnsharedLocalWrites,
    );
    expect(relay.writes.where(_manifest), hasLength(1));
    final invite = await sender.inviteLink(group);
    final decoded = InviteFragmentCodec.decode(invite.fragment);
    for (final sentinel in [source.shareToken, source.sessionToken]) {
      expect(decoded.groupTitle, isNot(contains(sentinel)));
      expect(
        decoded.members.map((seat) => seat.localDisplayName).join(' '),
        isNot(contains(sentinel)),
      );
    }
    await receiver.join(invite.toString());
    expect(await _sync(receiver, group), PublishResult.advertised);
    expect(
      (await receiver.project(group)).expenses,
      hasLength(preview.rows.length),
    );
    expect(
      (await receiver.project(group)).netBalancesByPocket,
      (await sender.project(group)).netBalancesByPocket,
    );
    final backup = await sender.exportBackup(group);
    final secret = (await sender.keys.loadGroupSecret(group))!;
    final replay = MemoryLedgerStore();
    addTearDown(replay.close);
    try {
      await BagatelleBackupCodec(secret)
          .importAndMerge(backup.bytes, groupId: group, ledger: replay);
    } finally {
      secret.fillRange(0, secret.length, 0);
    }
    for (final device in [sender.ledger, receiver.ledger, replay]) {
      final metadata = await device.readLocalGroup(group);
      for (final sentinel in [source.shareToken, source.sessionToken]) {
        expect(metadata?.localTitle, isNot(contains(sentinel)));
        expect(metadata?.charterJson, isNot(contains(sentinel)));
      }
      for (final row in await device.readOps(group)) {
        for (final sentinel in [source.shareToken, source.sessionToken]) {
          expect(
            utf8.decode(row.op.unsignedCoreBytes),
            isNot(contains(sentinel)),
          );
          expect(
            row.openings.values.every(
              (value) => !value.value.contains(sentinel),
            ),
            isTrue,
          );
        }
      }
    }
    for (final sentinel in [source.shareToken, source.sessionToken]) {
      expect(
        relay.writes.every(
          (event) => !jsonEncode(event.toJson()).contains(sentinel),
        ),
        isTrue,
      );
      expect(String.fromCharCodes(backup.bytes), isNot(contains(sentinel)));
    }
  });

  for (final unavailable in [1, 4]) {
    test(
      'publishes and reads with $unavailable of five relays unavailable',
      () async {
        final root = await Directory.systemTemp.createTemp('five-relays-');
        addTearDown(() => root.delete(recursive: true));
        final upgradeStarted = Completer<void>();
        final releaseUpgrade = Completer<void>();
        final serviceUnavailable = await _LoopbackRelay.start(
          root,
          refusal: HttpStatus.serviceUnavailable,
          beforeRefusal: () async {
            if (!upgradeStarted.isCompleted) upgradeStarted.complete();
            await releaseUpgrade.future;
          },
        );
        addTearDown(serviceUnavailable.close);
        SecurityContext.defaultContext.setTrustedCertificates(
          serviceUnavailable.certificate,
        );
        final relays = [
          serviceUnavailable,
          for (var i = 1; i < 5; i++)
            await _LoopbackRelay.listen(
              serviceUnavailable.context,
              serviceUnavailable.certificate,
              refusal: i < unavailable ? HttpStatus.badGateway : null,
            ),
        ];
        for (final relay in relays.skip(1)) {
          addTearDown(relay.close);
        }
        final urls = relays.map((relay) => relay.url).toList();
        final sender = await _openDevice(root, 'sender', defaultRelays: urls);
        final receiver = await _openDevice(root, 'receiver');
        final group = await sender.create(
          title: 'Five loopback relays',
          members: [(name: 'Sender', weight: 1), (name: 'Receiver', weight: 1)],
          currency: Currency.eur,
          policy: AccountingPolicy.twoPocketFiatPreserved,
        );
        expect(await sender.relays(group), urls);
        final invite = await sender.inviteLink(group);
        expect(await receiver.join(invite.toString()), group);
        expect(await receiver.relays(group), urls);

        final inFlight = sender.synchronize(group);
        late final SignedLedgerOp expense;
        try {
          await upgradeStarted.future.timeout(const Duration(seconds: 4));
          // Deliberately leave the upgrade unanswered while the user's expense
          // and projection complete. An immediate 503 alone could mask awaiting
          // network I/O on the local write path.
          expense = await _expense(
            sender,
            group,
            'Still editable',
            _euros,
            900,
          ).timeout(const Duration(seconds: 2));
          final view = await sender
              .project(group)
              .timeout(const Duration(seconds: 2));
          expect(view.expenses.single.rootOpId, expense.opId);
          expect(serviceUnavailable.refusals, isEmpty);
        } finally {
          releaseUpgrade.complete();
          expect(await inFlight, PublishResult.advertised);
        }

        expect(await receiver.synchronize(group), PublishResult.advertised);
        expect(await _label(receiver, group, expense.opId), 'Still editable');
        expect(
          (await receiver.project(group)).expenses.single.expense.amount,
          BigInt.from(900),
        );
        expect(
          serviceUnavailable.refusals,
          contains(HttpStatus.serviceUnavailable),
        );
        expect(
          relays.take(unavailable).expand((relay) => relay.writes),
          isEmpty,
        );
        expect(
          relays
              .skip(unavailable)
              .where((relay) => relay.writes.any(_manifest)),
          hasLength(5 - unavailable),
        );
      },
    );
  }

  test('three encrypted workspaces recover over WSS without restoring a '
      'redacted opening', () async {
    final root = await Directory.systemTemp.createTemp('bagatelle-recovery-');
    addTearDown(() => root.delete(recursive: true));
    final relay = await _LoopbackRelay.start(root);
    addTearDown(relay.close);

    // dart:io's shared WebSocket client uses the isolate's default context.
    // Trust only the generated local certificate in this test-file isolate.
    SecurityContext.defaultContext.setTrustedCertificates(relay.certificate);
    final a = await _openDevice(root, 'a');
    final b = await _openDevice(root, 'b');
    final group = await a.create(
      title: 'Relay qualification',
      members: [(name: 'Device A', weight: 1), (name: 'Device B', weight: 1)],
      currency: Currency.eur,
      policy: AccountingPolicy.twoPocketFiatPreserved,
    );
    await a.configureRelays(group, [relay.url]);
    final cafe = await _expense(a, group, 'Secret Cafe', _euros, 4250);
    final metro = await _expense(a, group, 'Metro', Pocket.sats, 15000);
    final invite = await a.inviteLink(group);
    expect(invite.scheme, 'bagatelle');
    expect(invite.host, 'invite');
    expect(invite.fragment.startsWith('bagatelle=v1.'), isTrue);
    expect(await _sync(a, group), PublishResult.advertised);
    final initial = relay.writes.toList();
    final originalManifest = initial.singleWhere(_manifest);
    final originalChunks = initial.where(_chunk).map((e) => e.id).toSet();
    expect(originalChunks, isNotEmpty);

    expect(await b.join(invite.toString()), group);
    expect(await b.relays(group), [relay.url]);
    expect((await b.ledger.readOps(group)).map((row) => row.op.opId), [
      (await a.project(group)).genesis!.opId,
    ]);
    await b.claim(group, _guest);
    expect(await _sync(b, group), PublishResult.advertised);
    final before = await b.project(group);
    expect(await b.boundMember(group, before), _guest);
    expect(await _label(b, group, cafe.opId), 'Secret Cafe');
    expect(await _label(b, group, metro.opId), 'Metro');
    expect(before.netBalancesByPocket, {
      _euros: {_creator: BigInt.from(2125), _guest: BigInt.from(-2125)},
      Pocket.sats: {_creator: BigInt.from(7500), _guest: BigInt.from(-7500)},
    });
    final oldBackup = await b.exportBackup(group);

    final redaction = await a.append(
      group,
      EvidenceRedacted(targetOpId: cafe.opId, fieldId: CommitmentFieldId.label),
    );
    final voiding = await a.append(group, OpVoided(targetOpId: cafe.opId));
    final checkpoint = relay.writes.length;
    expect(await _sync(a, group), PublishResult.advertised);
    final replacement = relay.writes.skip(checkpoint).toList();
    final nextManifest = replacement.singleWhere(_manifest);
    final delete = replacement.singleWhere(
      (event) => event.kind == 5 && event.pubkey == originalManifest.pubkey,
    );
    final nextChunks = replacement.where(_chunk).toList();
    expect(nextChunks, isNotEmpty);
    expect(nextManifest.pubkey, originalManifest.pubkey);
    expect(nextManifest.id, isNot(originalManifest.id));
    for (final chunk in nextChunks) {
      expect(
        replacement.indexOf(chunk),
        lessThan(replacement.indexOf(nextManifest)),
      );
    }
    expect(
      replacement.indexOf(nextManifest),
      lessThan(replacement.indexOf(delete)),
    );
    expect(
      delete.tags.where((tag) => tag.first == 'e').map((tag) => tag[1]),
      unorderedEquals(originalChunks),
    );
    expect(relay.events.keys.toSet().intersection(originalChunks), isEmpty);
    expect(await _sync(b, group), PublishResult.advertised);
    await _expectRedacted(b, group, cafe, metro, redaction, voiding);

    // A real pre-redaction export is an independent source for replay.
    await b.importBackup(group, oldBackup.bytes);
    await _expectRedacted(b, group, cafe, metro, redaction, voiding);
    expect(
      await _sync(b, group),
      isIn([PublishResult.advertised, PublishResult.unchanged]),
    );

    final c = await _openDevice(root, 'c');
    expect(await c.listGroups(), isEmpty);
    expect({
      a.ledger.instanceUuid,
      b.ledger.instanceUuid,
      c.ledger.instanceUuid,
    }, hasLength(3));
    expect(await c.join(invite.toString()), group);
    final seed = await c.ledger.readOps(group);
    expect(seed.map((row) => row.op.opId), [
      (await a.project(group)).genesis!.opId,
    ]);
    expect(seed.single.openings, isEmpty);
    final recoveryStart = relay.reads.length;
    expect(await _sync(c, group), PublishResult.advertised);
    await _expectCleanRecoveryChunks(c, group, relay.reads.skip(recoveryStart));
    await _expectRedacted(c, group, cafe, metro, redaction, voiding);
    final recovered = await c.project(group);
    expect(
      recovered.netBalancesByPocket,
      (await a.project(group)).netBalancesByPocket,
    );
    expect(
      recovered.members[_guest]?.authorXOnlyPubkeyHex,
      before.members[_guest]?.authorXOnlyPubkeyHex,
    );
    expect(relay.connections, 3);

    for (final device in ['a', 'b', 'c']) {
      for (final store in ['ledger', 'sync']) {
        final database = File('${root.path}/$device/$store.sqlite');
        final file = await database.open();
        try {
          final header = await file.read(16);
          expect(header, hasLength(16));
          expect(header, isNot(orderedEquals('SQLite format 3\x00'.codeUnits)));
        } finally {
          await file.close();
        }
      }
    }
  });
}

Future<int> _timerGap(Future<void> Function() action) async {
  final clock = Stopwatch()..start();
  var last = 0;
  var max = 0;
  final timer = Timer.periodic(const Duration(milliseconds: 10), (_) {
    final now = clock.elapsedMilliseconds;
    if (now - last > max) max = now - last;
    last = now;
  });
  try {
    await action();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    return max;
  } finally {
    timer.cancel();
  }
}

Future<GroupWorkspace> _openDevice(
  Directory root,
  String name, {
  List<Uri> defaultRelays = const [],
  Duration debounce = const Duration(hours: 1),
}) async {
  final path = '${root.path}/$name';
  await Directory(path).create();
  // Only the platform keychain is substituted; both databases use their
  // normal SQLite3MC openers, generated keys and background writers.
  final secrets = InMemorySecretsStore();
  addTearDown(secrets.close);
  final keys = BagatelleKeyManager(secrets);
  final key = (await keys.getOrCreateDatabaseKey(DatabaseSlot.ledger))
      .copyBytes();
  late final LedgerRepository ledger;
  try {
    ledger = LedgerRepository(
      await LedgerDatabase.openNative('$path/ledger.sqlite', key),
    );
  } finally {
    key.fillRange(0, key.length, 0);
  }
  addTearDown(ledger.close);
  final sync = await SyncStore.openNative('$path/sync.sqlite', keys);
  addTearDown(sync.close);
  final workspace = GroupWorkspace(
    ledger: ledger,
    secrets: secrets,
    keys: keys,
    syncStore: sync,
    historicalQuote: (_, _) async => null,
    spotQuote: (_) async => null,
    inviteBase: Uri.parse('bagatelle://invite'),
    defaultRelays: defaultRelays,
    syncDebounce: debounce,
    deferredSyncRetry: const Duration(hours: 1),
  );
  addTearDown(workspace.dispose);
  return workspace;
}

Future<SignedLedgerOp> _expense(
  GroupWorkspace workspace,
  GroupId group,
  String label,
  Pocket pocket,
  int amount,
) async {
  final opening = FieldOpening.fresh(
    fieldId: CommitmentFieldId.label,
    value: label,
  );
  return workspace.append(
    group,
    ExpenseAdded(
      kind: ExpenseKind.expense,
      pocket: pocket,
      amount: BigInt.from(amount),
      payerId: _creator,
      participants: [
        ExpenseShareSpec(memberId: _creator),
        ExpenseShareSpec(memberId: _guest),
      ],
      occurredAtUtcMinute: workspace.nowMinute,
      labelCommitmentHex: await CommitmentManager.computeCommitmentHex(opening),
    ),
    openings: {CommitmentFieldId.label: opening},
  );
}

Future<PublishResult> _sync(GroupWorkspace workspace, GroupId group) async {
  for (var attempt = 0; ; attempt++) {
    final result = await workspace.synchronize(group, force: true);
    if (result != PublishResult.deferred || attempt == 3) return result;
    // The real writer can briefly defer a replacement rather than publish a
    // Nostr timestamp in the future.
    await Future<void>.delayed(const Duration(seconds: 1));
  }
}

Future<String?> _label(GroupWorkspace device, GroupId group, OpId id) async =>
    (await device.ledger.readOps(group))
        .singleWhere((row) => row.op.opId == id)
        .openings[CommitmentFieldId.label]
        ?.value;

Future<void> _expectRedacted(
  GroupWorkspace device,
  GroupId group,
  SignedLedgerOp cafe,
  SignedLedgerOp metro,
  SignedLedgerOp redaction,
  SignedLedgerOp voiding,
) async {
  final rows = await device.ledger.readOps(group);
  expect(rows.singleWhere((row) => row.op.opId == cafe.opId).openings, isEmpty);
  expect(
    rows.expand((row) => row.openings.values).map((opening) => opening.value),
    isNot(contains('Secret Cafe')),
  );
  expect(
    rows.map((row) => row.op.opId),
    containsAll([redaction.opId, voiding.opId]),
  );
  expect(await _label(device, group, metro.opId), 'Metro');
  final projection = await device.project(group);
  expect(projection.voidedOpIds, contains(cafe.opId));
  expect(projection.expenses.single.rootOpId, metro.opId);
  expect(projection.expenses.single.expense.amount, BigInt.from(15000));
  expect(
    projection.netBalancesByPocket[_euros]?.values ?? const <BigInt>[],
    everyElement(BigInt.zero),
  );
  expect(projection.netBalancesByPocket[Pocket.sats], {
    _creator: BigInt.from(7500),
    _guest: BigInt.from(-7500),
  });
}

bool _manifest(NostrNip01Event event) =>
    event.kind == historyKind && event.tag('d') == manifestDTag;
bool _chunk(NostrNip01Event event) =>
    event.kind == historyKind &&
    (event.tag('d')?.startsWith('chunk:') ?? false);

Future<void> _expectCleanRecoveryChunks(
  GroupWorkspace device,
  GroupId group,
  Iterable<NostrNip01Event> frames,
) async {
  final secret = (await device.keys.loadGroupSecret(group))!;
  final codec = EnvelopeCodec(secret);
  secret.fillRange(0, secret.length, 0);
  final labels = <String>[];
  for (final event in frames.where(_chunk)) {
    final sealed = event.envelope();
    final opened = await codec.open(
      sealed,
      expectedType: SyncPayloadType.chunk,
      outerPubkeyHex: event.pubkey,
      kind: event.kind,
      dTag: event.tag('d'),
      expectedChunkHashHex: Bytes32.sha256(sealed).toHex(),
    );
    final entries = LedgerWireCodec.decodeChunk(
      opened.body,
      groupId: group,
      opIdsCount:
          (jsonDecode(utf8.decode(opened.body)) as List<Object?>).length,
    );
    labels.addAll(
      entries
          .expand((entry) => entry.openings.values)
          .map((opening) => opening.value),
    );
  }
  expect(labels, contains('Metro'));
  expect(labels, isNot(contains('Secret Cafe')));
}

/// The loopback server implements the NIP-01 frames and filter subset used by
/// the workspace, and honors NIP-09 event-ID requests from the original author.
final class _LoopbackRelay {
  _LoopbackRelay(
    this._server,
    this.context,
    this.certificate,
    this._refusal,
    this._beforeRefusal,
  );

  final HttpServer _server;
  final SecurityContext context;
  final String certificate;
  final int? _refusal;
  final Future<void> Function()? _beforeRefusal;
  final refusals = <int>[];
  final writes = <NostrNip01Event>[];
  final reads = <NostrNip01Event>[];
  final events = <String, NostrNip01Event>{};
  final _replaced = <(int, String, String), NostrNip01Event>{};
  final _sockets = <WebSocket>{};
  int connections = 0;

  Uri get url => Uri(scheme: 'wss', host: '127.0.0.1', port: _server.port);

  static Future<_LoopbackRelay> start(
    Directory dir, {
    int? refusal,
    Future<void> Function()? beforeRefusal,
  }) async {
    final cert = '${dir.path}/relay.pem';
    final key = '${dir.path}/relay-key.pem';
    final generated = await Process.run('openssl', [
      'req',
      '-x509',
      '-newkey',
      'rsa:2048',
      '-nodes',
      '-days',
      '1',
      '-subj',
      '/CN=127.0.0.1',
      '-addext',
      'subjectAltName=IP:127.0.0.1',
      '-out',
      cert,
      '-keyout',
      key,
    ]);
    expect(
      generated.exitCode,
      0,
      reason: 'OpenSSL must generate the loopback TLS certificate',
    );
    final context = SecurityContext()
      ..useCertificateChain(cert)
      ..usePrivateKey(key);
    await File(key).delete();
    return listen(
      context,
      cert,
      refusal: refusal,
      beforeRefusal: beforeRefusal,
    );
  }

  static Future<_LoopbackRelay> listen(
    SecurityContext context,
    String cert, {
    int? refusal,
    Future<void> Function()? beforeRefusal,
  }) async {
    final server = await HttpServer.bindSecure(
      InternetAddress.loopbackIPv4,
      0,
      context,
    );
    final relay = _LoopbackRelay(server, context, cert, refusal, beforeRefusal);
    server.listen(relay._upgrade);
    return relay;
  }

  Future<void> _upgrade(HttpRequest request) async {
    if (_refusal case final status?) {
      await _beforeRefusal?.call();
      request.response.statusCode = status;
      refusals.add(status);
      await request.response.close();
      return;
    }
    final socket = await WebSocketTransformer.upgrade(request);
    _sockets.add(socket);
    connections++;
    socket.listen(
      (frame) => _receive(socket, jsonDecode(frame as String)),
      onDone: () => _sockets.remove(socket),
    );
  }

  void _receive(WebSocket socket, Object? frame) {
    switch (frame) {
      case ['EVENT', final Object json]:
        final event = NostrNip01Event.fromJson(json);
        writes.add(event);
        if (event.kind == 5) {
          for (final tag in event.tags) {
            if (tag case ['e', final id]
                when events[id]?.pubkey == event.pubkey) {
              events.remove(id);
            }
          }
        } else {
          final address = event.tag('d');
          if (event.kind == historyKind && address != null) {
            final coordinate = (event.kind, event.pubkey, address);
            final old = _replaced[coordinate];
            if (old == null ||
                event.createdAt > old.createdAt ||
                (event.createdAt == old.createdAt &&
                    event.id.compareTo(old.id) <= 0)) {
              if (old != null) events.remove(old.id);
              _replaced[coordinate] = event;
              events[event.id] = event;
            }
          }
        }
        socket.add(jsonEncode(['OK', event.id, true, '']));
      case ['REQ', final String id, final Map<String, Object?> filter]:
        final sorted =
            events.values.where((event) => _matches(event, filter)).toList()
              ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        for (final event in sorted.take(
          filter['limit'] as int? ?? sorted.length,
        )) {
          reads.add(event);
          socket.add(jsonEncode(['EVENT', id, event.toJson()]));
        }
        socket.add(jsonEncode(['EOSE', id]));
      case ['CLOSE', String()]:
        break;
      default:
        throw StateError('Unexpected loopback relay frame');
    }
  }

  static bool _matches(NostrNip01Event event, Map<String, Object?> filter) {
    return filter.entries.every(
      (entry) => switch (entry.key) {
        'ids' => (entry.value as List<Object?>).contains(event.id),
        'authors' => (entry.value as List<Object?>).contains(event.pubkey),
        'kinds' => (entry.value as List<Object?>).contains(event.kind),
        '#d' || '#t' => (entry.value as List<Object?>).contains(
          event.tag(entry.key.substring(1)),
        ),
        'limit' => true,
        _ => throw StateError('Unexpected loopback relay filter: ${entry.key}'),
      },
    );
  }

  Future<void> close() async {
    await Future.wait(_sockets.toList().map((socket) => socket.close()));
    await _server.close(force: true);
  }
}
