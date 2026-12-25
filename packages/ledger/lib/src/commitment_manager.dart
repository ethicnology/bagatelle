import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:primitives/primitives.dart';
import 'package:webcrypto/webcrypto.dart';

import 'ledger_op.dart';

final class FieldOpening {
  FieldOpening({
    required this.fieldId,
    required Uint8List salt32,
    required this.value,
  }) : salt32 = Uint8List.fromList(salt32).asUnmodifiableView() {
    if (salt32.length != 32) throw ArgumentError('Expected 32 salt bytes');
    if (utf8.decode(utf8.encode(value)) != value) {
      throw const FormatException('Expected lossless UTF-8 opening');
    }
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
}
