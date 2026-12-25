import 'dart:typed_data';

import 'package:primitives/primitives.dart';
import 'package:test/test.dart';

void main() {
  const adapter = Secp256k1Adapter();
  test('BIP-340 vector 0 derives the key, signs, and verifies', () {
    // https://github.com/bitcoin/bips/blob/master/bip-0340/test-vectors.csv
    final secret = Uint8List(32)..[31] = 3;
    final message = Uint8List(32);
    final aux = Uint8List(32);
    final public = _bytes(
      'f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f9',
    );
    final signature = _bytes(
      'e907831f80848d1069a5371b402410364bdf1c5f8307b0084c55f1ce2dca8215'
      '25f66a4a85ea8b71e482a74f382d2ce5ebeee8fdb2172f477df4900d310536c0',
    );
    expect(adapter.deriveXOnlyPubkey(secret), public);
    expect(
      adapter.signBip340(
        secretKey32: secret,
        message32: message,
        auxRand32: aux,
      ),
      signature,
    );
    expect(
      adapter.verifyBip340(
        xOnlyPubkey32: public,
        message32: message,
        signature64: signature,
      ),
      isTrue,
    );
    final randomized = adapter.signBip340(
      secretKey32: secret,
      message32: message,
    );
    expect(
      adapter.verifyBip340(
        xOnlyPubkey32: public,
        message32: message,
        signature64: randomized,
      ),
      isTrue,
    );
    message[0] = 1;
    expect(
      adapter.verifyBip340(
        xOnlyPubkey32: public,
        message32: message,
        signature64: signature,
      ),
      isFalse,
    );
    expect(
      adapter.verifyBip340(
        xOnlyPubkey32: _bytes('ff' * 32),
        message32: message,
        signature64: signature,
      ),
      isFalse,
    );
    expect(() => adapter.deriveXOnlyPubkey(Uint8List(32)), throwsArgumentError);
  });

  test(
    'BOLT11 donation vector recovers from the raw digest, not a message prefix',
    () {
      // BOLT #11 CC BY 4.0: https://github.com/lightning/bolts/blob/master/11-payment-encoding.md#examples
      final digest = _bytes(
        '6daf4d488be41ce7cbb487cab1ef2975e5efcea879b20d421f0ef86b07cbb987',
      );
      final signature = _bytes(
        '8d3ce9e28357337f62da0162d9454df827f83cfe499aeb1c1db349d4d8112742'
        '5e434ca29929406c23bba1ae8ac6ca32880b38d4bf6ff874024cac34ba9625f1',
      );
      final public = _bytes(
        '03e7156ae33b0a208d0744199163177e909e80176e55d97a2f221ede0f934dd9ad',
      );
      expect(
        adapter.recoverCompactEcdsaPubkey(
          messageHash32: digest,
          signature64: signature,
          recoveryId: 1,
        ),
        public,
      );
      expect(
        adapter.recoverCompactEcdsaPubkey(
          messageHash32: digest,
          signature64: signature,
          recoveryId: 0,
        ),
        isNot(public),
      );
      for (final invalid in [-1, 2, 3, 4, 27]) {
        expect(
          adapter.recoverCompactEcdsaPubkey(
            messageHash32: digest,
            signature64: signature,
            recoveryId: invalid,
          ),
          isNull,
        );
      }
      expect(
        adapter.recoverCompactEcdsaPubkey(
          messageHash32: digest,
          signature64: Uint8List(64),
          recoveryId: 0,
        ),
        isNull,
      );
    },
  );
}

Uint8List _bytes(String value) =>
    decodeLowerHex(value, length: value.length ~/ 2);
