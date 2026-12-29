import 'dart:convert';
import 'dart:typed_data';

import 'package:webcrypto/webcrypto.dart';

Future<String> generatePublicPem(Null _) async {
  final pair = await RsassaPkcs1V15PrivateKey.generateKey(
    2048,
    BigInt.from(65537),
    Hash.sha256,
  );
  return rsaPublicPemFromSpki(await pair.publicKey.exportSpkiKey());
}

const _algorithm = [
  0x06,
  0x09,
  0x2a,
  0x86,
  0x48,
  0x86,
  0xf7,
  0x0d,
  0x01,
  0x01,
  0x01,
  0x05,
  0x00,
];

/// Accepts only canonical DER for an RSA-2048 public key with exponent 65537.
/// After validation, the inner DER already is the required PKCS#1 sequence.
String rsaPublicPemFromSpki(Uint8List spki) {
  if (spki.length > 512) _invalidKey();
  final root = _Der(spki);
  final info = _Der(root.read(0x30));
  root.end();
  if (!_same(info.read(0x30), _algorithm)) _invalidKey();
  final bits = info.read(0x03);
  info.end();
  if (bits.isEmpty || bits.first != 0) _invalidKey();
  final pkcs1 = Uint8List.sublistView(bits, 1);
  final inner = _Der(pkcs1);
  final key = _Der(inner.read(0x30));
  inner.end();
  final modulus = key.read(0x02);
  if (modulus.length != 257 ||
      modulus.first != 0 ||
      modulus[1] < 128 ||
      modulus.last.isEven ||
      !_same(key.read(0x02), const [1, 0, 1])) {
    _invalidKey();
  }
  key.end();
  final base64Der = base64.encode(pkcs1);
  final pem = StringBuffer('-----BEGIN RSA PUBLIC KEY-----\n');
  for (var index = 0; index < base64Der.length; index += 64) {
    final end = index + 64;
    pem.writeln(
      base64Der.substring(
        index,
        end < base64Der.length ? end : base64Der.length,
      ),
    );
  }
  return (pem..writeln('-----END RSA PUBLIC KEY-----')).toString();
}

bool _same(List<int> first, List<int> second) {
  if (first.length != second.length) return false;
  for (var i = 0; i < first.length; i++) {
    if (first[i] != second[i]) return false;
  }
  return true;
}

Never _invalidKey() => throw const FormatException('Invalid RSA public key');

final class _Der {
  _Der(this.bytes);
  final Uint8List bytes;
  int _offset = 0;

  int _octet() {
    if (_offset == bytes.length) _invalidKey();
    return bytes[_offset++];
  }

  Uint8List read(int tag) {
    if (_octet() != tag) _invalidKey();
    var length = _octet();
    if (length >= 128) {
      final count = length & 127;
      if (count < 1 || count > 2) _invalidKey();
      length = _octet();
      if (length == 0) _invalidKey();
      if (count == 2) length = (length << 8) | _octet();
      if (length < 128) _invalidKey();
    }
    final end = _offset + length;
    if (end > bytes.length) _invalidKey();
    final result = Uint8List.sublistView(bytes, _offset, end);
    _offset = end;
    return result;
  }

  void end() {
    if (_offset != bytes.length) _invalidKey();
  }
}
