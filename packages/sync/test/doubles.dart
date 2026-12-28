import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';
import 'package:sync/sync.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

export 'support_native.dart' if (dart.library.js_interop) 'support_web.dart';

final alice = MemberId('m0');
final bob = MemberId('m1');
final seed = Uint8List.fromList(List.generate(32, (i) => i));

Uint8List fixtureScalar(int value) => Uint8List(32)..[31] = value;
String pubkey(int value) => encodeLowerHex(
  const Secp256k1Adapter().deriveXOnlyPubkey(fixtureScalar(value)),
);

SignedLedgerOp genesis({bool inviteeReserved = false}) {
  final hlc = CoarseHlc(100, 0);
  return LedgerOpCodec.sign(
    hlc: hlc,
    payload: GroupCreated(
      genesisNonce16: '000102030405060708090a0b0c0d0e0f',
      accountingPolicy: AccountingPolicy.twoPocketFiatPreserved,
      defaultFiatCurrency: Currency.eur,
      members: [
        LedgerMemberSpec(id: alice, authorXOnlyPubkeyHex: pubkey(3)),
        LedgerMemberSpec(
          id: bob,
          defaultWeight: 2,
          authorXOnlyPubkeyHex: inviteeReserved ? null : pubkey(4),
          claimXOnlyPubkeyHex: inviteeReserved ? pubkey(4) : null,
        ),
      ],
      hlc: hlc,
    ),
    secretKey32: fixtureScalar(3),
    auxRand32: Uint8List(32),
  );
}

SignedLedgerOp sign(
  SignedLedgerOp root,
  LedgerOpPayload payload, {
  int minute = 101,
  int author = 3,
  List<SignedLedgerOp>? parents,
}) => LedgerOpCodec.sign(
  groupId: root.groupId,
  hlc: CoarseHlc(minute, 0),
  causalParents: (parents ?? [root]).map((op) => op.opId),
  payload: payload,
  secretKey32: fixtureScalar(author),
  auxRand32: Uint8List(32),
);

ExpenseAdded expense({
  int amount = 100,
  MemberId? payer,
  String? commitment,
  WirePaymentEvidence? evidence,
}) => ExpenseAdded(
  kind: ExpenseKind.expense,
  pocket: Pocket.sats,
  amount: BigInt.from(amount),
  payerId: payer ?? alice,
  participants: [ExpenseShareSpec(memberId: payer == bob ? alice : bob)],
  occurredAtUtcMinute: 99,
  labelCommitmentHex: commitment,
  evidence: evidence,
);

final class PersistentTestSecrets extends SecretsStore {
  final _memory = InMemorySecretsStore();
  @override
  bool get isPersistent => true;
  @override
  Future<Uint8List?> read(String key) => _memory.read(key);
  @override
  Future<void> write(String key, Uint8List value) => _memory.write(key, value);
  @override
  Future<bool> writeIfAbsent(String key, Uint8List value) =>
      _memory.writeIfAbsent(key, value);
  @override
  Future<void> delete(String key) => _memory.delete(key);
  @override
  void close() => _memory.close();
}

/// In-process transport that uses the actual JSON WebSocket protocol. It can
/// keep historical manifests to model replay and inconsistent relay views.
final class TestRelay {
  TestRelay(String name) : uri = Uri.parse('wss://$name.invalid');
  final Uri uri;
  final events = <String, NostrNip01Event>{};
  final attempts = <NostrNip01Event>[];
  final accepted = <NostrNip01Event>[];
  final queries = <Map<String, Object?>>[];
  final liveSubscribed = Completer<void>();
  final _subscriptions = <(_TestChannel, String), Map<String, Object?>>{};
  FutureOr<bool> Function(NostrNip01Event) accept = (_) => true;
  bool disconnectBeforeEose = false;
  bool ignoreTagFilter = false;
  bool discoveryLimitFilled = false;

  RelayConnection connect({Duration timeout = const Duration(seconds: 1)}) =>
      RelayConnection(
        uri,
        wsFactory: (_) => _TestChannel(this),
        timeout: timeout,
      );

  Future<void> _receive(_TestChannel channel, String wire) async {
    switch (jsonDecode(wire)) {
      case ['EVENT', final Object data]:
        final event = NostrNip01Event.fromJson(data);
        attempts.add(event);
        final decision = accept(event);
        final ok = decision is bool ? decision : await decision;
        if (ok) {
          accepted.add(event);
          if (event.kind != liveKind) events[event.id] = event;
          for (final entry in _subscriptions.entries) {
            if (_matches(event, entry.value)) {
              entry.key.$1.send(['EVENT', entry.key.$2, event.toJson()]);
            }
          }
        }
        channel.send(['OK', event.id, ok, ok ? '' : 'rejected']);
      case ['REQ', final String id, final Map<String, Object?> filter]:
        queries.add(filter);
        if (disconnectBeforeEose) {
          unawaited(channel.close());
          return;
        }
        _subscriptions[(channel, id)] = filter;
        if (filter['kinds'] case [liveKind] when !liveSubscribed.isCompleted) {
          liveSubscribed.complete();
        }
        final flooded =
            discoveryLimitFilled &&
            filter['limit'] == 1024 &&
            filter['#t'] != null &&
            filter['authors'] == null;
        if (filter['limit'] != 0 && !flooded) {
          for (final event in events.values.where(
            (event) => _matches(event, filter),
          )) {
            channel.send(['EVENT', id, event.toJson()]);
          }
        }
        channel.send(['EOSE', id]);
      case ['CLOSE', final String id]:
        _subscriptions.remove((channel, id));
    }
  }

  bool _matches(NostrNip01Event event, Map<String, Object?> filter) {
    for (final entry in filter.entries) {
      if (entry.key == '#t' && ignoreTagFilter) continue;
      final actual = switch (entry.key) {
        'kinds' => event.kind,
        'authors' => event.pubkey,
        'ids' => event.id,
        '#t' => event.tag('t'),
        '#d' => event.tag('d'),
        _ => null,
      };
      if (entry.key != 'limit' &&
          !(entry.value as List<Object?>).contains(actual)) {
        return false;
      }
    }
    return true;
  }

  void _close(_TestChannel channel) =>
      _subscriptions.removeWhere((key, _) => key.$1 == channel);
}

final class _TestChannel implements WebSocketChannel {
  _TestChannel(this.relay);
  final TestRelay relay;
  final _incoming = StreamController<Object?>();
  late final _TestSink _sink = _TestSink(this);
  @override
  Future<void> get ready async {}
  @override
  Stream<Object?> get stream => _incoming.stream;
  @override
  WebSocketSink get sink => _sink;

  void send(List<Object?> message) => _incoming.add(jsonEncode(message));
  Future<void> close() async {
    relay._close(this);
    await _incoming.close();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _TestSink implements WebSocketSink {
  _TestSink(this.channel);
  final _TestChannel channel;
  @override
  void add(Object? data) =>
      unawaited(channel.relay._receive(channel, data as String));
  @override
  Future<void> close([int? closeCode, String? closeReason]) => channel.close();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
