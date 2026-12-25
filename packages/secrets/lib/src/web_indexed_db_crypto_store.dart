import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'secrets_store.dart';

/// Stores a non-extractable AES-GCM key directly in IndexedDB as a CryptoKey.
/// Ciphertext, without an exported key, is stored in a separate object store.
final class WebIndexedDbCryptoStore extends SecretsStore {
  WebIndexedDbCryptoStore._(this._db, this._key);

  final web.IDBDatabase _db;
  final web.CryptoKey _key;
  static const _keys = 'wrapping_keys';
  static const _entries = 'wrapped_secrets';
  static const _keyId = 'aes-gcm-v1';
  static const _ivLength = 12;
  static const _tagLength = 128;

  /// Degrades only at startup when browser facilities are unavailable. A
  /// broken stored key or a later authentication error is not a cache miss.
  static Future<SecretsStore> open({
    String databaseName = 'bagatelle.secrets.v1',
  }) async {
    web.IDBDatabase? db;
    try {
      if (!web.window.isSecureContext) return InMemorySecretsStore();
      db = await _openDatabase(databaseName);
      final key = await _loadOrCreateKey(db);
      return WebIndexedDbCryptoStore._(db, key);
    } on _InvalidWrappingKey {
      db?.close();
      throw StateError('Invalid or missing IndexedDB wrapping key');
    } on Object {
      db?.close();
      return InMemorySecretsStore();
    }
  }

  @override
  bool get isPersistent => true;

  @override
  Future<Uint8List?> read(String key) async {
    final blob = await _readValue(_db, _entries, key);
    if (blob == null) return null;
    if (!blob.isA<JSUint8Array>()) throw StateError('Invalid wrapped secret');
    final packed = (blob as JSUint8Array).toDart;
    if (packed.length < _ivLength + _tagLength ~/ 8) {
      throw StateError('Invalid wrapped secret length');
    }
    try {
      final plaintext = await web.window.crypto.subtle
          .decrypt(
            _parameters(key, packed.sublist(0, _ivLength)),
            _key,
            packed.sublist(_ivLength).toJS,
          )
          .toDart;
      return (plaintext as JSArrayBuffer).toDart.asUint8List();
    } on Object {
      throw StateError('IndexedDB secret authentication failed');
    }
  }

  @override
  Future<void> write(String key, Uint8List value) async {
    final blob = await _encrypt(key, value);
    final tx = _db.transaction(_entries.toJS, 'readwrite');
    final committed = _committed(tx);
    tx.objectStore(_entries).put(blob, key.toJS);
    await committed;
  }

  @override
  Future<bool> writeIfAbsent(String key, Uint8List value) async {
    final blob = await _encrypt(key, value);
    final tx = _db.transaction(_entries.toJS, 'readwrite');
    final committed = _committed(tx);
    final entries = tx.objectStore(_entries);
    var inserted = false;
    final query = entries.get(key.toJS);
    query.onsuccess = ((web.Event _) {
      if (query.result != null) return;
      entries.put(blob, key.toJS);
      inserted = true;
    }).toJS;
    await committed;
    return inserted;
  }

  @override
  Future<void> delete(String key) async {
    final tx = _db.transaction(_entries.toJS, 'readwrite');
    final committed = _committed(tx);
    tx.objectStore(_entries).delete(key.toJS);
    await committed;
  }

  @override
  void close() => _db.close();

  Future<JSUint8Array> _encrypt(String key, Uint8List value) async {
    final iv = Uint8List(_ivLength).toJS;
    web.window.crypto.getRandomValues(iv);
    final ivBytes = iv.toDart;
    final encrypted = await web.window.crypto.subtle
        .encrypt(
          _parameters(key, ivBytes),
          _key,
          Uint8List.fromList(value).toJS,
        )
        .toDart;
    final ciphertext = (encrypted as JSArrayBuffer).toDart.asUint8List();
    return (Uint8List(_ivLength + ciphertext.length)
          ..setRange(0, _ivLength, ivBytes)
          ..setRange(_ivLength, _ivLength + ciphertext.length, ciphertext))
        .toJS;
  }

  // Bind each encrypted record to its logical storage key.
  static JSObject _parameters(String key, Uint8List iv) =>
      <String, Object>{
            'name': 'AES-GCM',
            'iv': iv.toJS,
            'tagLength': _tagLength,
            'additionalData': Uint8List.fromList(
              utf8.encode('bagatelle.secrets.v1/$key'),
            ).toJS,
          }.jsify()!
          as JSObject;

  static Future<web.IDBDatabase> _openDatabase(String name) {
    final request = web.window.indexedDB.open(name, 1);
    final result = Completer<web.IDBDatabase>();
    void unavailable() {
      if (!result.isCompleted) {
        result.completeError(StateError('IndexedDB unavailable'));
      }
    }

    final deadline = Timer(const Duration(seconds: 5), unavailable);
    request.onupgradeneeded = ((web.Event _) {
      if (result.isCompleted) {
        request.transaction?.abort();
        return;
      }
      final db = request.result as web.IDBDatabase;
      db.createObjectStore(_keys);
      db.createObjectStore(_entries);
    }).toJS;
    request.onsuccess = ((web.Event _) {
      final db = request.result as web.IDBDatabase;
      if (result.isCompleted) {
        db.close();
        return;
      }
      db.onversionchange = ((web.Event _) => db.close()).toJS;
      result.complete(db);
    }).toJS;
    request.onblocked = ((web.Event _) => unavailable()).toJS;
    request.onerror = ((web.Event _) => unavailable()).toJS;
    return result.future.whenComplete(deadline.cancel);
  }

  static Future<web.CryptoKey> _loadOrCreateKey(web.IDBDatabase db) async {
    final existing = await _readValue(db, _keys, _keyId);
    if (existing != null) return _validatedKey(existing);
    final fresh = await web.window.crypto.subtle
        .generateKey(
          ({'name': 'AES-GCM', 'length': 256}).jsify()!,
          false,
          ['encrypt'.toJS, 'decrypt'.toJS].toJS,
        )
        .toDart;
    // The read/insert transaction prevents two tabs keeping different keys.
    // Its requests are chained in callbacks, without an await in the tx.
    final tx = db.transaction([_keys.toJS, _entries.toJS].toJS, 'readwrite');
    var orphanedEntries = false;
    final committed = _committed(
      tx,
      error: () => orphanedEntries
          ? const _InvalidWrappingKey()
          : StateError('IndexedDB key write failed'),
    );
    final keys = tx.objectStore(_keys);
    final read = keys.get(_keyId.toJS);
    read.onsuccess = ((web.Event _) {
      if (read.result != null) return;
      final count = tx.objectStore(_entries).count();
      count.onsuccess = ((web.Event _) {
        if ((count.result as JSNumber).toDartInt != 0) {
          orphanedEntries = true;
          tx.abort();
        } else {
          keys.put(fresh, _keyId.toJS);
        }
      }).toJS;
    }).toJS;
    await committed;
    // Read the structured clone instead of treating an in-memory key as durable.
    return _validatedKey(await _readValue(db, _keys, _keyId));
  }

  static web.CryptoKey _validatedKey(JSAny? value) {
    if (value == null || !value.isA<web.CryptoKey>()) {
      throw const _InvalidWrappingKey();
    }
    final key = value as web.CryptoKey;
    final algorithm = key.algorithm as _AesAlgorithm;
    final usages = (key.usages as JSArray<JSString>).toDart;
    if (key.extractable ||
        key.type != 'secret' ||
        algorithm.name != 'AES-GCM' ||
        algorithm.length != 256 ||
        usages.length != 2 ||
        !usages.any((usage) => usage.toDart == 'encrypt') ||
        !usages.any((usage) => usage.toDart == 'decrypt')) {
      throw const _InvalidWrappingKey();
    }
    return key;
  }

  static Future<JSAny?> _readValue(
    web.IDBDatabase db,
    String store,
    String key,
  ) async {
    final tx = db.transaction(store.toJS, 'readonly');
    final committed = _committed(tx);
    final request = tx.objectStore(store).get(key.toJS);
    await committed;
    return request.result;
  }

  static Future<void> _committed(
    web.IDBTransaction tx, {
    Object Function()? error,
  }) {
    final done = Completer<void>();
    tx.oncomplete = ((web.Event _) => done.complete()).toJS;
    tx.onabort = ((web.Event _) {
      done.completeError(
        error?.call() ?? StateError('IndexedDB transaction aborted'),
      );
    }).toJS;
    return done.future;
  }
}

extension type _AesAlgorithm(JSObject _) implements JSObject {
  external String get name;
  external int get length;
}

final class _InvalidWrappingKey implements Exception {
  const _InvalidWrappingKey();
}
