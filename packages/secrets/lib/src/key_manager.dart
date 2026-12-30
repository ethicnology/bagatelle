import 'dart:convert';
import 'dart:typed_data';

import 'package:primitives/primitives.dart';
import 'package:webcrypto/webcrypto.dart';

import 'secrets_store.dart';

enum DatabaseSlot { ledger, pricer, sync }

/// An independent local signing identity. Getters return defensive copies.
final class Secp256k1Keypair {
  Secp256k1Keypair._(this._private, this._public);
  final Uint8List _private;
  final Uint8List _public;

  Uint8List get secretKey32 => _private.sublist(0);
  Uint8List get xOnlyPubkey32 => _public.sublist(0);
}

final class BagatelleKeyManager {
  const BagatelleKeyManager(this._store);
  final SecretsStore _store;

  static const _secp = Secp256k1Adapter();
  // Public v1 wire constant: these 32 ASCII bytes must never change.
  static const _tagSalt = 'bagatelle.discovery-tag.salt.v1!';
  static const _tagInfo = 'bagatelle.tag.v1';

  Future<DatabaseKey32> getOrCreateDatabaseKey(DatabaseSlot slot) async {
    final name = 'db.v1/${slot.name}';
    final key = await _getOrCreate(name, _random32);
    try {
      await flush();
      final durable = await _store.read(name);
      if (durable == null) throw StateError('Missing durable database key');
      try {
        if (durable.length != key.length) {
          throw StateError('Invalid durable database key');
        }
        var difference = 0;
        for (var i = 0; i < key.length; i++) {
          difference |= key[i] ^ durable[i];
        }
        if (difference != 0) throw StateError('Database key did not persist');
      } finally {
        durable.fillRange(0, durable.length, 0);
      }
      return DatabaseKey32(key);
    } finally {
      key.fillRange(0, key.length, 0);
    }
  }

  Future<void> flush() => _store.flush();

  Uint8List generateGroupSecret() => _random32();

  Future<void> saveGroupSecret(GroupId group, Uint8List secret32) =>
      _store.write('group.v1/${group.toHex()}', _copySecret(secret32));

  Future<Uint8List?> loadGroupSecret(GroupId group) async {
    final stored = await _store.read('group.v1/${group.toHex()}');
    if (stored == null) return null;
    if (stored.length != 32) throw StateError('Invalid stored group secret');
    return stored;
  }

  Future<Uint8List> deriveDiscoveryTagKey(Uint8List groupSecret32) async {
    final copy = _copySecret(groupSecret32);
    try {
      final hkdf = await HkdfSecretKey.importRawKey(copy);
      return await hkdf.deriveBits(
        256,
        Hash.sha256,
        utf8.encode(_tagSalt),
        utf8.encode(_tagInfo),
      );
    } finally {
      copy.fillRange(0, copy.length, 0);
    }
  }

  Future<Uint8List> computeDiscoveryTag(
    Uint8List groupSecret32,
    List<int> contextBytes,
  ) async {
    final context = Uint8List.fromList(contextBytes);
    final key = await _discoveryHmac(groupSecret32);
    return key.signBytes(context);
  }

  Future<bool> verifyDiscoveryTag(
    Uint8List groupSecret32,
    List<int> contextBytes,
    List<int> tag,
  ) async {
    if (tag.length != 32 || tag.any((byte) => byte < 0 || byte > 255)) {
      return false;
    }
    final context = Uint8List.fromList(contextBytes);
    final signature = Uint8List.fromList(tag);
    final key = await _discoveryHmac(groupSecret32);
    return key.verifyBytes(signature, context);
  }

  Future<HmacSecretKey> _discoveryHmac(Uint8List groupSecret32) async {
    final derived = await deriveDiscoveryTagKey(groupSecret32);
    try {
      return await HmacSecretKey.importRawKey(derived, Hash.sha256);
    } finally {
      derived.fillRange(0, derived.length, 0);
    }
  }

  Future<Secp256k1Keypair> getOrCreateOuterNostrKeypair(GroupId group) =>
      _getOrCreatePair('outer.v1/${group.toHex()}');

  Future<Secp256k1Keypair> rotateOuterNostrKeypair(GroupId group) async {
    final entry = _generatePair();
    await _store.write('outer.v1/${group.toHex()}', entry);
    await flush();
    return _readPair(entry);
  }

  Future<Secp256k1Keypair> getOrCreateMemberAuthorKeypair(
    GroupId group,
    MemberId member,
  ) => _getOrCreatePair('author.v1/${group.toHex()}/${member.value}');

  Future<Secp256k1Keypair> _getOrCreatePair(String key) async {
    final entry = await _getOrCreate(key, _generatePair);
    try {
      await flush();
      return _readPair(entry);
    } finally {
      entry.fillRange(0, entry.length, 0);
    }
  }

  Future<Uint8List> _getOrCreate(
    String key,
    Uint8List Function() generate,
  ) async {
    final existing = await _store.read(key);
    if (existing != null) return existing;
    final fresh = generate();
    if (await _store.writeIfAbsent(key, fresh)) return fresh;
    final winner = await _store.read(key);
    if (winner == null) {
      throw StateError('Secret removed during initialization');
    }
    return winner;
  }

  static Uint8List _random32() {
    final value = Uint8List(32);
    fillRandomBytes(value);
    return value;
  }

  static Uint8List _copySecret(Uint8List bytes) {
    if (bytes.length != 32) {
      throw ArgumentError('Expected a 32-byte group secret');
    }
    return Uint8List.fromList(bytes);
  }

  static Uint8List _generatePair() {
    // Rejection sampling of valid scalar encodings; no derived outer secret.
    for (var attempt = 0; attempt < 16; attempt++) {
      final seed = _random32();
      try {
        final pubkey = _secp.deriveXOnlyPubkey(seed);
        return Uint8List(64)
          ..setRange(0, 32, seed)
          ..setRange(32, 64, pubkey);
      } on ArgumentError {
        continue;
      } finally {
        seed.fillRange(0, seed.length, 0);
      }
    }
    throw StateError('Could not generate a valid signing key');
  }

  static Secp256k1Keypair _readPair(Uint8List entry) {
    if (entry.length != 64) throw StateError('Invalid stored signing keypair');
    final secret = entry.sublist(0, 32);
    final pubkey = entry.sublist(32);
    try {
      if (Bytes32(_secp.deriveXOnlyPubkey(secret)) == Bytes32(pubkey)) {
        return Secp256k1Keypair._(secret, pubkey);
      }
    } on ArgumentError {
      // The error holds no material to expose to the caller.
    }
    throw StateError('Invalid stored signing keypair');
  }
}
