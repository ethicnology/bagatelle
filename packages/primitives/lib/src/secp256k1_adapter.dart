import 'dart:typed_data';

import 'package:blockchain_utils/blockchain_utils.dart';
import 'package:blockchain_utils/crypto/crypto/keys/utils/ecdsa.dart';

/// The sole boundary for the application's secp256k1 vendor operations.
final class Secp256k1Adapter {
  const Secp256k1Adapter();

  Uint8List deriveXOnlyPubkey(Uint8List secretKey32) {
    final key = _privateKey(secretKey32);
    try {
      return Uint8List.fromList(key.publicKey.toXOnlyBytes());
    } finally {
      key.dispose();
    }
  }

  Uint8List signBip340({
    required Uint8List secretKey32,
    required Uint8List message32,
    Uint8List? auxRand32,
  }) => _signWithKey(secretKey32, (_) => message32, auxRand32: auxRand32);

  /// Sign a message that commits to its own author, without constructing
  /// and deriving the vendor key twice.
  Uint8List signBip340ForAuthor({
    required Uint8List secretKey32,
    required Uint8List Function(Uint8List author32) messageForAuthor,
    Uint8List? auxRand32,
  }) => _signWithKey(
    secretKey32,
    (key) => messageForAuthor(Uint8List.fromList(key.publicKey.toXOnlyBytes())),
    auxRand32: auxRand32,
  );

  Uint8List _signWithKey(
    Uint8List secretKey32,
    Uint8List Function(Secp256k1PrivateKey) getMessage, {
    Uint8List? auxRand32,
  }) {
    if (auxRand32 != null && auxRand32.length != 32) {
      throw ArgumentError(
        'BIP-340 message and optional auxiliary randomness must be 32 bytes',
      );
    }
    final key = _privateKey(secretKey32);
    try {
      final message32 = getMessage(key);
      if (message32.length != 32) {
        throw ArgumentError('BIP-340 message must be 32 bytes');
      }
      final signature = key.signBip340(
        Secp256k1Bip340SigningParams(digest: message32, aux: auxRand32),
      );
      return Uint8List(64)
        ..setRange(0, 32, signature.r)
        ..setRange(32, 64, signature.s);
    } finally {
      key.dispose();
    }
  }

  bool verifyBip340({
    required Uint8List xOnlyPubkey32,
    required Uint8List message32,
    required Uint8List signature64,
  }) {
    if (xOnlyPubkey32.length != 32 ||
        message32.length != 32 ||
        signature64.length != 64) {
      return false;
    }
    try {
      return ISecp256k1VerificationKey.verifyBip340SignatureUsingXOnly(
        xOnly: xOnlyPubkey32,
        digest: message32,
        signature: IECDSASignature.fromBytes(signature64),
      );
    } on BuError {
      return false;
    }
  }

  Uint8List? recoverCompactEcdsaPubkey({
    required Uint8List messageHash32,
    required Uint8List signature64,
    required int recoveryId,
  }) {
    if (messageHash32.length != 32 ||
        signature64.length != 64 ||
        recoveryId < 0 ||
        recoveryId > 3) {
      return null;
    }
    // Vendor 8.0.1 drops the overflow bit and would recover the wrong key.
    // Do not accept a parity-only recovery for these inputs.
    if (recoveryId >= 2) return null;
    try {
      final point = Secp256k1EcdsaUtils.recoverPublicKey(
        hash: messageHash32,
        signature: IECDSASignature(
          r: Uint8List.sublistView(signature64, 0, 32),
          s: Uint8List.sublistView(signature64, 32),
          recoveryId: recoveryId,
        ),
      );
      if (point.isIdentity()) return null;
      return Uint8List.fromList(point.toBytes());
    } on BuError {
      return null;
    }
  }
}

Secp256k1PrivateKey _privateKey(Uint8List bytes) {
  try {
    return Secp256k1PrivateKey.fromBytes(bytes);
  } on BuError {
    throw ArgumentError('Invalid secp256k1 secret key');
  }
}
