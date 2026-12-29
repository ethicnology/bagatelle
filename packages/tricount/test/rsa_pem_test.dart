import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:tricount/src/rsa_pem.dart';
import 'package:webcrypto/webcrypto.dart';

void main() {
  test(
    'strict SPKI conversion rejects wrong structure and noncanonical DER',
    () async {
      final pair = await RsassaPkcs1V15PrivateKey.generateKey(
        2048,
        BigInt.from(65537),
        Hash.sha256,
      );
      final spki = await pair.publicKey.exportSpkiKey();
      expect(
        rsaPublicPemFromSpki(spki),
        startsWith('-----BEGIN RSA PUBLIC KEY-----\n'),
      );
      final oidEnd = spki.indexOf(0x2a) + 8;
      final bitString = spki.indexOf(0x03, oidEnd + 1);
      expect(bitString, greaterThan(0));

      for (final malformed in [
        Uint8List.fromList([...spki, 0]),
        Uint8List.fromList(spki.take(spki.length - 1).toList()),
        Uint8List.fromList(spki)..[0] = 0x31,
        Uint8List.fromList(spki)..[1] = 0x80,
        Uint8List.fromList([spki[0], 0x83, 0, ...spki.skip(2)]),
        Uint8List.fromList(spki)..[oidEnd] ^= 1,
        Uint8List.fromList(spki)..[bitString + 4] = 1,
        Uint8List.fromList(spki)..[spki.length - 1] = 3,
        Uint8List.fromList(spki)..[spki.length - 6] &= 0xfe,
      ]) {
        expect(
          () => rsaPublicPemFromSpki(malformed),
          throwsA(
            isA<FormatException>().having(
              (error) => error.toString(),
              'redacted',
              'FormatException: Invalid RSA public key',
            ),
          ),
        );
      }
    },
  );
}
