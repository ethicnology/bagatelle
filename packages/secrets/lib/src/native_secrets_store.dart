import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'secrets_store.dart';

/// Native secure storage. A single app isolate owns writes.
final class NativeSecretsStore extends SecretsStore {
  NativeSecretsStore({
    this._androidBarrier,
    this._storage = const FlutterSecureStorage(
      aOptions: AndroidOptions(
        resetOnError: false,
        storageNamespace: 'bagatelle.secrets.v1',
      ),
      iOptions: IOSOptions(
        accessibility: KeychainAccessibility.first_unlock_this_device,
        accountName: 'bagatelle.secrets.v1',
      ),
      mOptions: MacOsOptions(
        accessibility: KeychainAccessibility.first_unlock_this_device,
        accountName: 'bagatelle.secrets.v1',
      ),
    ),
  });

  final FlutterSecureStorage _storage;
  final Future<void> Function()? _androidBarrier;
  int _revision = 0;
  int _syncedRevision = -1;
  static final _writes = <String, Future<void>>{};

  @override
  bool get isPersistent => true;

  @override
  Future<Uint8List?> read(String key) async {
    final encoded = await _storage.read(key: key);
    if (encoded == null) return null;
    try {
      return base64Url.decode(encoded);
    } on FormatException {
      // A format exception from the decoder can contain the secret input.
      throw StateError('Malformed entry in native secure storage');
    }
  }

  @override
  Future<void> write(String key, Uint8List value) {
    final encoded = base64Url.encode(value);
    return _queueWrite(
      key,
      () => _mutate(() => _storage.write(key: key, value: encoded)),
    );
  }

  @override
  Future<bool> writeIfAbsent(String key, Uint8List value) {
    final encoded = base64Url.encode(value);
    return _queueWrite(key, () async {
      if (await _storage.containsKey(key: key)) return false;
      await _mutate(() => _storage.write(key: key, value: encoded));
      return true;
    });
  }

  @override
  Future<void> delete(String key) =>
      _queueWrite(key, () => _mutate(() => _storage.delete(key: key)));

  Future<void> _mutate(Future<void> Function() write) async {
    try {
      await write();
    } finally {
      // A plugin failure is not proof that no mutation happened.
      _revision++;
    }
  }

  @override
  Future<void> flush() async {
    final barrier = _androidBarrier;
    if (!Platform.isAndroid && barrier == null) return;
    if (barrier == null) {
      throw StateError('Native secure storage durability barrier unavailable');
    }
    final revision = _revision;
    if (_syncedRevision >= revision) return;
    await barrier();
    if (_syncedRevision < revision) _syncedRevision = revision;
  }

  @override
  void close() {}

  static Future<T> _queueWrite<T>(String key, Future<T> Function() action) {
    final next = (_writes[key] ?? Future<void>.value()).then((_) => action());
    late final Future<void> tail;
    tail = next
        .then<void>((_) {}, onError: (Object _, StackTrace _) {})
        .whenComplete(() {
          if (identical(_writes[key], tail)) _writes.remove(key);
        });
    _writes[key] = tail;
    return next;
  }
}
