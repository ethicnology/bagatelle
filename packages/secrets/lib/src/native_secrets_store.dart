import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'secrets_store.dart';

/// Native secure storage. A single app isolate owns writes.
final class NativeSecretsStore extends SecretsStore {
  const NativeSecretsStore({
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
    return _queueWrite(key, () => _storage.write(key: key, value: encoded));
  }

  @override
  Future<bool> writeIfAbsent(String key, Uint8List value) {
    final encoded = base64Url.encode(value);
    return _queueWrite(key, () async {
      if (await _storage.containsKey(key: key)) return false;
      await _storage.write(key: key, value: encoded);
      return true;
    });
  }

  @override
  Future<void> delete(String key) =>
      _queueWrite(key, () => _storage.delete(key: key));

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
