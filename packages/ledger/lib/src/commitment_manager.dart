import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:primitives/primitives.dart';
import 'package:webcrypto/webcrypto.dart';

import 'commitment_platform_stub.dart'
    if (dart.library.js_interop) 'commitment_platform_web.dart';
import 'ledger_op.dart';

const maxFieldOpeningUtf8Bytes = 256;

// Match an invoice-shaped Bech32 token without relying on its checksum. Even a
// damaged or mixed-case copy must not leak its raw invoice fields to a relay.
final _bolt11Token = RegExp(
  r'ln(?:bcrt|bc|tbs|tb|sb)(?:[0-9]+[munp]?)?1[023456789acdefghjklmnpqrstuvwxyz]{6,}',
  caseSensitive: false,
);

final class FieldOpening {
  FieldOpening({
    required this.fieldId,
    required Uint8List salt32,
    required this.value,
  }) : salt32 = Uint8List.fromList(salt32).asUnmodifiableView() {
    if (salt32.length != 32) throw ArgumentError('Expected 32 salt bytes');
    if (!isAllowedValue(value)) {
      throw const FormatException('Invalid detachable opening value');
    }
  }

  static bool isAllowedValue(String value) {
    if (value.length > maxFieldOpeningUtf8Bytes ||
        _bolt11Token.hasMatch(value)) {
      return false;
    }
    final bytes = utf8.encode(value);
    return bytes.length <= maxFieldOpeningUtf8Bytes &&
        utf8.decode(bytes) == value;
  }

  factory FieldOpening.fresh({
    required CommitmentFieldId fieldId,
    required String value,
  }) {
    final random = Random.secure();
    final salt = Uint8List.fromList(
      List.generate(32, (_) => random.nextInt(256)),
    );
    return FieldOpening(fieldId: fieldId, salt32: salt, value: value);
  }

  final CommitmentFieldId fieldId;
  final Uint8List salt32;
  final String value;
}

abstract final class CommitmentManager {
  static Future<String> computeCommitmentHex(FieldOpening opening) async {
    if (needsLocalCommitmentHmac) {
      return encodeLowerHex(Uint8List.fromList(_localSign(opening)));
    }
    final key = await HmacSecretKey.importRawKey(opening.salt32, Hash.sha256);
    return encodeLowerHex(await key.signBytes(_payload(opening)));
  }

  static Future<bool> verify(String commitmentHex, FieldOpening opening) async {
    final Uint8List expected;
    try {
      expected = decodeLowerHex(commitmentHex, length: 32);
    } on FormatException {
      return false;
    }
    if (needsLocalCommitmentHmac) {
      final actual = _localSign(opening);
      var difference = 0;
      for (var i = 0; i < 32; i++) {
        difference |= actual[i] ^ expected[i];
      }
      return difference == 0;
    }
    final key = await HmacSecretKey.importRawKey(opening.salt32, Hash.sha256);
    return key.verifyBytes(expected, _payload(opening));
  }

  static Future<Map<CommitmentFieldId, FieldOpening>> verifyAndFilterOpenings(
    SignedLedgerOp op,
    Map<CommitmentFieldId, FieldOpening> candidateOpenings,
  ) async {
    final commitments = op.commitments;
    final verified = <CommitmentFieldId, FieldOpening>{};
    for (final candidate in Map.of(candidateOpenings).entries) {
      final commitment = commitments[candidate.key];
      if (commitment == null || candidate.key != candidate.value.fieldId) {
        continue;
      }
      try {
        if (await verify(commitment, candidate.value)) {
          verified[candidate.key] = candidate.value;
        }
      } on Exception {
        // If verification is unavailable, keep the independent signed core.
        continue;
      } on UnsupportedError {
        continue;
      }
    }
    return Map.unmodifiable(verified);
  }

  static Uint8List _payload(FieldOpening opening) =>
      commitmentPayload(opening.fieldId, utf8.encode(opening.value));

  // Same protocol bytes and per-opening salt. This does not provide
  // any fallback for group-secret cryptography.
  static List<int> _localSign(FieldOpening opening) => crypto.Hmac(
    crypto.sha256,
    opening.salt32,
  ).convert(_payload(opening)).bytes;
}
