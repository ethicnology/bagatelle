import 'dart:convert';
import 'dart:typed_data';

import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';

/// Compile with dart2js. Running inside a browser also exercises IndexedDB
/// across reopens, or the degraded backend if IndexedDB is unavailable.
Future<void> main() async {
  final store = await WebIndexedDbCryptoStore.open(
    databaseName: 'bagatelle.secrets.compile-probe',
  );
  final manager = BagatelleKeyManager(store);
  final seed = Uint8List.fromList(List.generate(32, (i) => i));
  final context = utf8.encode('bagatelle-discovery-v1');
  final tag = await manager.computeDiscoveryTag(seed, context);
  if (encodeLowerHex(tag) !=
          '6a5068bfbe27c01c740b32c2162d899abda87e781e2d6a63e952c243e54772fb' ||
      !await manager.verifyDiscoveryTag(seed, context, tag)) {
    throw StateError('Unexpected discovery tag');
  }
  await manager.getOrCreateDatabaseKey(DatabaseSlot.pricer);
  final group = GroupId.hash(const [1]);
  final pair = await manager.getOrCreateOuterNostrKeypair(group);
  final signature = const Secp256k1Adapter().signBip340(
    secretKey32: pair.secretKey32,
    message32: seed,
  );
  if (!const Secp256k1Adapter().verifyBip340(
    xOnlyPubkey32: pair.xOnlyPubkey32,
    message32: seed,
    signature64: signature,
  )) {
    throw StateError('Invalid BIP-340 probe signature');
  }
  final value = manager.generateGroupSecret();
  await manager.saveGroupSecret(group, value);
  final persistent = store.isPersistent;
  store.close();
  final reopened = await WebIndexedDbCryptoStore.open(
    databaseName: 'bagatelle.secrets.compile-probe',
  );
  try {
    final read = await BagatelleKeyManager(reopened).loadGroupSecret(group);
    if (persistent
        ? read == null || Bytes32(read) != Bytes32(value)
        : read != null) {
      throw StateError('Wrong secret durability');
    }
  } finally {
    await reopened.delete('db.v1/pricer');
    await reopened.delete('group.v1/${group.toHex()}');
    await reopened.delete('outer.v1/${group.toHex()}');
    reopened.close();
  }
}
