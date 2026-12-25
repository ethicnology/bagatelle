import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:primitives/primitives.dart';

import 'sanitize.dart';

sealed class PaymentEvidence {
  const PaymentEvidence();

  VerificationStatus get verificationStatus;
}

final class OnChainEvidence extends PaymentEvidence {
  OnChainEvidence({required this.network, required this.txid, this.vout}) {
    decodeLowerHex(txid, length: 32);
    if (vout case final index? when index < 0) {
      throw ArgumentError('Output index cannot be negative');
    }
  }

  final BitcoinNetwork network;
  final String txid;
  final int? vout;

  @override
  VerificationStatus get verificationStatus => VerificationStatus.unverifiedRef;

  Uri explorerUri({String baseUrl = 'https://mempool.space'}) {
    final base = Uri.parse(baseUrl);
    if ((base.scheme != 'https' && base.scheme != 'http') ||
        base.host.isEmpty ||
        base.userInfo.isNotEmpty ||
        base.hasQuery ||
        base.hasFragment) {
      throw const FormatException('Expected an HTTP(S) explorer base URL');
    }
    final prefix = switch (network) {
      BitcoinNetwork.mainnet || BitcoinNetwork.regtest => null,
      BitcoinNetwork.testnet => 'testnet',
      BitcoinNetwork.signet => 'signet',
    };
    if (network == BitcoinNetwork.regtest &&
        base.host.toLowerCase() == 'mempool.space') {
      throw UnsupportedError('Regtest requires a local explorer');
    }
    return base.replace(
      pathSegments: [
        ...base.pathSegments.where((segment) => segment.isNotEmpty),
        ?prefix,
        'tx',
        txid,
      ],
    );
  }
}

final class LightningEvidence extends PaymentEvidence {
  LightningEvidence({
    required this.paymentHash,
    this.preimage,
    this.amountMsat,
    this.invoiceTimestampUtc,
    this.payeePubkeyHex,
  }) : hasMatchingPreimage = preimage == null
           ? false
           : sha256.convert(decodeLowerHex(preimage, length: 32)).toString() ==
                 paymentHash {
    // A supplied preimage here is a disclosed receipt, not key material.
    decodeLowerHex(paymentHash, length: 32);
    if (amountMsat case final amount? when amount <= BigInt.zero) {
      throw ArgumentError('Lightning amount must be positive');
    }
    if (invoiceTimestampUtc case final time? when !time.isUtc) {
      throw ArgumentError('Expected UTC');
    }
    if (payeePubkeyHex case final key?) {
      final bytes = decodeLowerHex(key, length: 33);
      if (bytes.first != 2 && bytes.first != 3) {
        throw const FormatException('Expected a compressed public key');
      }
    }
  }

  final String paymentHash;
  final String? preimage;
  final BigInt? amountMsat;
  final DateTime? invoiceTimestampUtc;
  final String? payeePubkeyHex;
  final bool hasMatchingPreimage;

  @override
  VerificationStatus get verificationStatus => hasMatchingPreimage
      ? VerificationStatus.preimageVerified
      : VerificationStatus.unverifiedRef;
}

final class ExternalRefEvidence extends PaymentEvidence {
  ExternalRefEvidence({required String note}) : note = sanitizeNote(note) {
    final length = utf8.encode(this.note).length;
    if (length < 1 || length > 160) {
      throw ArgumentError('External reference must be 1–160 UTF-8 bytes');
    }
  }

  final String note;

  @override
  VerificationStatus get verificationStatus => VerificationStatus.unverifiedRef;
}
