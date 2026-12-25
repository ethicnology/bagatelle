import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:webcrypto/webcrypto.dart';

import 'payloads.dart';

final class NostrNip01Event {
  NostrNip01Event._(
    this.id,
    this.pubkey,
    this.createdAt,
    this.kind,
    List<List<String>> tags,
    this.content,
    this.sig,
  ) : tags = List.unmodifiable(tags.map(List<String>.unmodifiable));

  factory NostrNip01Event.sign({
    required Secp256k1Keypair keypair,
    required int createdAt,
    required int kind,
    required List<List<String>> tags,
    String content = '',
  }) {
    final pubkey = encodeLowerHex(keypair.xOnlyPubkey32);
    _validate(createdAt, kind, tags, content);
    final id = _digest(pubkey, createdAt, kind, tags, content);
    final secret = keypair.secretKey32;
    final aux = Uint8List(32);
    try {
      fillRandomBytes(aux);
      return NostrNip01Event._(
        id.toHex(),
        pubkey,
        createdAt,
        kind,
        tags,
        content,
        encodeLowerHex(
          _curve.signBip340(
            secretKey32: secret,
            message32: id.toBytes(),
            auxRand32: aux,
          ),
        ),
      );
    } finally {
      secret.fillRange(0, secret.length, 0);
      aux.fillRange(0, aux.length, 0);
    }
  }

  factory NostrNip01Event.fromJson(Object? value) {
    if (value is! JsonObject) {
      throw const FormatException('Invalid relay event');
    }
    final id = value['id'] as String;
    final pubkey = value['pubkey'] as String;
    final createdAt = value['created_at'] as int;
    final kind = value['kind'] as int;
    final tags = (value['tags'] as List<Object?>)
        .map((tag) => (tag as List<Object?>).cast<String>())
        .toList();
    final content = value['content'] as String;
    final sig = value['sig'] as String;
    _validate(createdAt, kind, tags, content);
    final digest = _digest(pubkey, createdAt, kind, tags, content);
    if (digest.toHex() != id ||
        !_curve.verifyBip340(
          xOnlyPubkey32: decodeLowerHex(pubkey, length: 32),
          message32: digest.toBytes(),
          signature64: decodeLowerHex(sig, length: 64),
        )) {
      throw const FormatException('Invalid relay signature');
    }
    return NostrNip01Event._(id, pubkey, createdAt, kind, tags, content, sig);
  }

  static const _curve = Secp256k1Adapter();
  final String id;
  final String pubkey;
  final int createdAt;
  final int kind;
  final List<List<String>> tags;
  final String content;
  final String sig;

  JsonObject toJson() => {
    'id': id,
    'pubkey': pubkey,
    'created_at': createdAt,
    'kind': kind,
    'tags': tags,
    'content': content,
    'sig': sig,
  };

  /// Duplicate tags must not produce an ambiguous authenticated context.
  String? tag(String name) {
    final matches = tags.where((tag) => tag.first == name).toList();
    if (matches.isEmpty) return null;
    if (matches.length != 1 || matches.single.length != 2) {
      throw const FormatException('Ambiguous event tag');
    }
    return matches.single[1];
  }

  Uint8List envelope() {
    final bytes = base64Decode(content);
    if (base64Encode(bytes) != content) {
      throw const FormatException('Invalid envelope encoding');
    }
    return bytes;
  }

  static Bytes32 _digest(
    String pubkey,
    int createdAt,
    int kind,
    List<List<String>> tags,
    String content,
  ) => Bytes32.sha256(jsonBytes([0, pubkey, createdAt, kind, tags, content]));

  static void _validate(
    int time,
    int kind,
    List<List<String>> tags,
    String content,
  ) {
    if (time < 0 ||
        time > 0x1fffffffffffff ||
        kind < 0 ||
        kind > 65535 ||
        content.length > 34000 ||
        tags.length > 256 ||
        tags.any(
          (tag) =>
              tag.isEmpty ||
              tag.length > 8 ||
              tag.any(
                (part) =>
                    part.length > 128 ||
                    part.codeUnits.any((byte) => byte < 32 || byte > 126),
              ),
        )) {
      throw const FormatException('Invalid relay event bounds');
    }
  }
}

typedef WebSocketFactory = WebSocketChannel Function(Uri url);

typedef RelayQueryResult = ({List<NostrNip01Event> events, bool completedEose});

final class RelayConnection {
  RelayConnection(
    this.url, {
    WebSocketFactory? wsFactory,
    this.timeout = const Duration(seconds: 8),
  }) : _factory = wsFactory ?? WebSocketChannel.connect {
    if (url.host.isEmpty ||
        url.userInfo.isNotEmpty ||
        url.hasFragment ||
        (url.scheme != 'wss' && !(wsFactory != null && url.scheme == 'ws'))) {
      throw ArgumentError('Expected a secure relay URL');
    }
  }

  final Uri url;
  final Duration timeout;
  final WebSocketFactory _factory;
  final _publishes = <String, Completer<bool>>{};
  final _requests = <String, _RelayRequest>{};
  Future<void>? _connecting;
  WebSocketChannel? _channel;
  StreamSubscription<Object?>? _listener;
  var _nextId = 0;
  var _closed = false;

  Future<bool> publish(NostrNip01Event event) async {
    try {
      await _connect();
      final existing = _publishes[event.id];
      if (existing != null) return await existing.future;
      final ok = _publishes[event.id] = Completer<bool>();
      try {
        _send(['EVENT', event.toJson()]);
        return await ok.future.timeout(timeout, onTimeout: () => false);
      } finally {
        if (identical(_publishes[event.id], ok)) _publishes.remove(event.id);
        if (!ok.isCompleted) ok.complete(false);
      }
    } on Object {
      return false;
    }
  }

  Future<List<NostrNip01Event>> query(JsonObject filter) async =>
      (await queryWithStatus(filter)).events;

  Future<RelayQueryResult> queryWithStatus(JsonObject filter) async {
    try {
      await _connect();
      final channel = _channel;
      final id = 'b${_nextId++}';
      final request = _requests[id] = _RelayRequest();
      try {
        _send(['REQ', id, filter]);
        await request.done.future.timeout(timeout, onTimeout: () {});
        return (
          events: List<NostrNip01Event>.unmodifiable(request.events.values),
          completedEose: request.completedEose,
        );
      } finally {
        _requests.remove(id);
        if (channel != null && identical(_channel, channel)) {
          try {
            _send(['CLOSE', id]);
          } on Object {
            _disconnect();
          }
        }
      }
    } on Object {
      return (events: const <NostrNip01Event>[], completedEose: false);
    }
  }

  Stream<NostrNip01Event> watch(JsonObject filter) async* {
    await _connect();
    final id = 'b${_nextId++}';
    final stream = StreamController<NostrNip01Event>();
    final request = _requests[id] = _RelayRequest(live: stream);
    try {
      _send(['REQ', id, filter]);
      yield* stream.stream;
    } finally {
      _requests.remove(id);
      if (_channel != null) _send(['CLOSE', id]);
      if (!stream.isClosed) unawaited(stream.close());
      if (!request.done.isCompleted) request.done.complete();
    }
  }

  Future<void> _connect() {
    if (_closed) throw StateError('Relay connection is closed');
    return _connecting ??= _open();
  }

  Future<void> _open() async {
    // Also turn synchronous factory errors into failed connection attempts.
    await Future<void>.value();
    WebSocketChannel? opening;
    try {
      if (_closed) throw StateError('Relay connection is closed');
      final channel = opening = _channel = _factory(url);
      _listener = channel.stream.listen(
        _onMessage,
        onError: (Object _, StackTrace _) {
          if (identical(_channel, channel)) _disconnect();
        },
        onDone: () {
          if (identical(_channel, channel)) _disconnect();
        },
      );
      await channel.ready.timeout(timeout);
      if (!identical(_channel, channel)) throw StateError('Relay disconnected');
    } on Object {
      if (identical(_channel, opening)) _disconnect();
      rethrow;
    }
  }

  void _send(List<Object?> message) => _channel!.sink.add(jsonEncode(message));

  void _onMessage(Object? message) {
    if (message is! String || message.length > 48000) return;
    try {
      switch (jsonDecode(message)) {
        case ['OK', final String id, final bool accepted, _]:
          final ok = _publishes[id];
          if (ok != null && !ok.isCompleted) ok.complete(accepted);
        case ['EVENT', final String id, final Object event]:
          final req = _requests[id];
          if (req != null &&
              !req.done.isCompleted &&
              req.events.length < 1024) {
            final parsed = NostrNip01Event.fromJson(event);
            if (req.live case final stream?) {
              stream.add(parsed);
            } else {
              req.events[parsed.id] = parsed;
            }
          }
        case ['EOSE', final String id]:
          final req = _requests[id];
          if (req != null && req.live == null && !req.done.isCompleted) {
            req.completedEose = true;
            req.done.complete();
          }
        case ['CLOSED', final String id, _]:
          if (_requests[id] case final req?) req.close();
      }
    } on Object {
      // A malformed relay message is isolated to this frame.
    }
  }

  void _disconnect() {
    final channel = _channel;
    final listener = _listener;
    _channel = null;
    _listener = null;
    _connecting = null;
    for (final publish in _publishes.values) {
      if (!publish.isCompleted) publish.complete(false);
    }
    for (final request in _requests.values) {
      request.close();
    }
    unawaited(listener?.cancel().catchError((Object _) {}));
    unawaited(channel?.sink.close().then<void>((_) {}, onError: (Object _) {}));
  }

  void close() {
    _closed = true;
    _disconnect();
  }
}

final class _RelayRequest {
  _RelayRequest({this.live});
  final StreamController<NostrNip01Event>? live;
  final done = Completer<void>();
  final events = <String, NostrNip01Event>{};
  bool completedEose = false;

  void close() {
    if (!done.isCompleted) done.complete();
    if (live case final stream? when !stream.isClosed) {
      unawaited(stream.close());
    }
  }
}
