import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';
import 'package:webcrypto/webcrypto.dart';

final _group = GroupId.hash(const [1]);
final _otherGroup = GroupId.hash(const [2]);
final _context = utf8.encode('bagatelle-discovery-v1');
const _secp = Secp256k1Adapter();

void main() {
  for (final slot in DatabaseSlot.values) {
    for (final substitute in [false, true]) {
      test(
        '${slot.name} refuses a dropped or substituted key ($substitute)',
        () async {
          final store = _FaultyDbSecrets(slot, substitute);
          addTearDown(store.close);
          await expectLater(
            BagatelleKeyManager(store).getOrCreateDatabaseKey(slot),
            throwsStateError,
          );
        },
      );
    }
  }

  test('keeps one different persistent database key for each slot', () async {
    final store = InMemorySecretsStore();
    final manager = BagatelleKeyManager(store);
    final reloaded = BagatelleKeyManager(store);
    final keys = <String>{};
    for (final slot in DatabaseSlot.values) {
      // Compare the key store's persisted test bytes rather than exposing the
      // opaque DatabaseKey32 material through its public interface.
      await Future.wait([
        manager.getOrCreateDatabaseKey(slot),
        reloaded.getOrCreateDatabaseKey(slot),
      ]);
      final first = (await store.read('db.v1/${slot.name}'))!;
      expect(first, hasLength(32));
      keys.add(encodeLowerHex(first));
      await reloaded.getOrCreateDatabaseKey(slot);
      expect(await store.read('db.v1/${slot.name}'), orderedEquals(first));
    }
    expect(keys, hasLength(3));
  });

  test('validates and copies group secrets by group', () async {
    final store = InMemorySecretsStore();
    final manager = BagatelleKeyManager(store);
    final secret = manager.generateGroupSecret();
    expect(secret, hasLength(32));
    expect(manager.generateGroupSecret(), isNot(orderedEquals(secret)));
    expect(await manager.loadGroupSecret(_group), isNull);
    await manager.saveGroupSecret(_group, secret);
    final original = secret.sublist(0);
    secret[0] ^= 1;
    final copy = (await manager.loadGroupSecret(_group))!;
    expect(copy, orderedEquals(original));
    copy[0] ^= 2;
    expect(await manager.loadGroupSecret(_group), orderedEquals(original));
    expect(await manager.loadGroupSecret(_otherGroup), isNull);
    expect(
      () => manager.saveGroupSecret(_group, Uint8List(31)),
      throwsArgumentError,
    );
  });

  test(
    'locks HKDF domain and HMAC vectors and verifies in the crypto backend',
    () async {
      final manager = BagatelleKeyManager(InMemorySecretsStore());
      final seed = Uint8List.fromList(List.generate(32, (i) => i));
      final key = await manager.deriveDiscoveryTagKey(seed);
      expect(
        encodeLowerHex(key),
        '6b6d0021f4ce1563bb2b596adef8738a7ab051b77ad58aef1554217b87809617',
      );
      final hkdf = await HkdfSecretKey.importRawKey(seed);
      final other = await hkdf.deriveBits(
        256,
        Hash.sha256,
        utf8.encode('bagatelle.discovery-tag.salt.v1!'),
        utf8.encode('bagatelle.aead.v1'),
      );
      expect(key, isNot(orderedEquals(other)));
      final tag = await manager.computeDiscoveryTag(seed, _context);
      expect(
        encodeLowerHex(tag),
        '6a5068bfbe27c01c740b32c2162d899abda87e781e2d6a63e952c243e54772fb',
      );
      expect(await manager.verifyDiscoveryTag(seed, _context, tag), isTrue);
      expect(
        await manager.verifyDiscoveryTag(seed, [..._context, 0], tag),
        isFalse,
      );
      expect(
        await manager.verifyDiscoveryTag(seed, _context, tag.sublist(1)),
        isFalse,
      );
      expect(
        await manager.verifyDiscoveryTag(
          seed,
          _context,
          tag.sublist(0)..[0] ^= 1,
        ),
        isFalse,
      );
    },
  );

  test(
    'separates outer, member, group and device keys, including on rotation',
    () async {
      final deviceA = BagatelleKeyManager(InMemorySecretsStore());
      final deviceB = BagatelleKeyManager(InMemorySecretsStore());
      final seed = deviceA.generateGroupSecret();
      for (final device in [deviceA, deviceB]) {
        await device.saveGroupSecret(_group, seed);
        await device.saveGroupSecret(_otherGroup, seed);
      }
      final outer = await deviceA.getOrCreateOuterNostrKeypair(_group);
      final repeated = await deviceA.getOrCreateOuterNostrKeypair(_group);
      expect(repeated.xOnlyPubkey32, orderedEquals(outer.xOnlyPubkey32));
      final pairs = [
        outer,
        await deviceB.getOrCreateOuterNostrKeypair(_group),
        await deviceA.getOrCreateOuterNostrKeypair(_otherGroup),
        await deviceA.getOrCreateMemberAuthorKeypair(_group, MemberId('m0')),
        await deviceA.getOrCreateMemberAuthorKeypair(_group, MemberId('m1')),
        await deviceA.getOrCreateMemberAuthorKeypair(
          _otherGroup,
          MemberId('m0'),
        ),
        await deviceA.rotateOuterNostrKeypair(_group),
      ];
      final expectedSeedPubkey = _secp.deriveXOnlyPubkey(seed);
      final distinctKeys = <String>{};
      for (final pair in pairs) {
        final digest = Uint8List(32);
        final signature = _secp.signBip340(
          secretKey32: pair.secretKey32,
          message32: digest,
        );
        expect(
          _secp.verifyBip340(
            xOnlyPubkey32: pair.xOnlyPubkey32,
            message32: digest,
            signature64: signature,
          ),
          isTrue,
        );
        expect(pair.xOnlyPubkey32, isNot(orderedEquals(expectedSeedPubkey)));
        distinctKeys.add(encodeLowerHex(pair.xOnlyPubkey32));
      }
      expect(distinctKeys, hasLength(pairs.length));
      expect(
        (await deviceA.getOrCreateOuterNostrKeypair(_group)).xOnlyPubkey32,
        orderedEquals(pairs.last.xOnlyPubkey32),
      );
      expect(
        (await deviceA.getOrCreateMemberAuthorKeypair(
          _group,
          MemberId('m0'),
        )).xOnlyPubkey32,
        orderedEquals(pairs[3].xOnlyPubkey32),
      );
    },
  );
}

final class _FaultyDbSecrets extends SecretsStore {
  _FaultyDbSecrets(this.slot, this.substitute);
  final DatabaseSlot slot;
  final bool substitute;
  final _inner = InMemorySecretsStore();
  @override
  bool get isPersistent => _inner.isPersistent;
  @override
  Future<Uint8List?> read(String key) => _inner.read(key);
  @override
  Future<void> write(String key, Uint8List value) => _inner.write(key, value);
  @override
  Future<bool> writeIfAbsent(String key, Uint8List value) async {
    if (key != 'db.v1/${slot.name}') return _inner.writeIfAbsent(key, value);
    if (substitute) {
      final different = Uint8List.fromList(value)..[0] ^= 1;
      await _inner.write(key, different);
      different.fillRange(0, different.length, 0);
    }
    return true;
  }

  @override
  Future<void> delete(String key) => _inner.delete(key);
  @override
  void close() => _inner.close();
}
