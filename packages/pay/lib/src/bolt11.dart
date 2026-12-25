import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:primitives/primitives.dart';

import 'sanitize.dart';

const _alphabet = 'qpzry9x8gf2tvdw0s3jn54khce6mua7l';
const _generators = [
  0x3b6a57b2,
  0x26508e6d,
  0x1ea119fa,
  0x3d4233dd,
  0x2a1462b3,
];
final _hrpPattern = RegExp(r'^ln(bcrt|bc|tbs|tb|sb)([0-9]+)?([munp])?$');
final _ascii = RegExp(r'^[!-~]+$');
final _curveOrder = BigInt.parse(
  'fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141',
  radix: 16,
);

enum Bolt11PasteStatus {
  valid,
  expiredPastReceipt,
  amountless,
  badChecksum,
  malformed,
  badSignature,
  testNetworkRejected,
  duplicateHash,
}

final class Bolt11Exception implements FormatException {
  const Bolt11Exception(this.status);

  final Bolt11PasteStatus status;

  @override
  String get message => status.name;
  @override
  Object? get source => null;
  @override
  int? get offset => null;
  @override
  String toString() => 'Invalid BOLT11 invoice: $message';
}

/// Verified invoice metadata. No original invoice or payment destination URI
/// is retained.
final class Bolt11Invoice {
  const Bolt11Invoice._({
    required this.network,
    required this.amountMsat,
    required this.timestampUtc,
    required this.sanitizedMemo,
    required this.paymentHash,
    required this.descriptionHash,
    required this.payeePubkeyHex,
    required this.expirySeconds,
    required this.minFinalCltvExpiry,
    required this.fallbackAddresses,
    required this.routeHints,
  });

  final BitcoinNetwork network;
  final BigInt? amountMsat;
  final DateTime timestampUtc;
  final String sanitizedMemo;
  final String paymentHash;
  final String? descriptionHash;
  final String payeePubkeyHex;
  final BigInt expirySeconds;
  final BigInt? minFinalCltvExpiry;
  final List<({int version, List<int> payload})> fallbackAddresses;
  final List<List<Bolt11RouteHop>> routeHints;

  bool isExpiredAt(DateTime now) =>
      BigInt.from(now.millisecondsSinceEpoch) >=
      BigInt.from(timestampUtc.millisecondsSinceEpoch) +
          expirySeconds * BigInt.from(1000);

  static Bolt11Invoice decode(String input) {
    const malformed = Bolt11Exception(Bolt11PasteStatus.malformed);
    const badSignature = Bolt11Exception(Bolt11PasteStatus.badSignature);
    if (_ascii.firstMatch(input)?.end != input.length ||
        (input != input.toLowerCase() && input != input.toUpperCase())) {
      throw malformed;
    }
    final invoice = input.toLowerCase();
    final separator = invoice.lastIndexOf('1');
    if (separator < 1 || invoice.length - separator - 1 < 7 + 104 + 6) {
      throw malformed;
    }
    final hrp = invoice.substring(0, separator);
    final hrpMatch = _hrpPattern.firstMatch(hrp);
    if (hrpMatch == null || hrpMatch.end != hrp.length) throw malformed;
    final network = switch (hrpMatch[1]) {
      'bc' => BitcoinNetwork.mainnet,
      'tb' => BitcoinNetwork.testnet,
      'bcrt' => BitcoinNetwork.regtest,
      'sb' || 'tbs' => BitcoinNetwork.signet,
      _ => throw malformed,
    };
    final amountMsat = _amount(hrpMatch[2], hrpMatch[3]);
    final words = <int>[];
    for (var i = separator + 1; i < invoice.length; i++) {
      final value = _alphabet.indexOf(invoice[i]);
      if (value < 0) throw malformed;
      words.add(value);
    }
    if (_polymod(hrp, words) != 1) {
      throw const Bolt11Exception(Bolt11PasteStatus.badChecksum);
    }

    final signatureStart = words.length - 6 - 104;
    final timestamp = DateTime.fromMillisecondsSinceEpoch(
      _integer(words.sublist(0, 7)).toInt() * 1000,
      isUtc: true,
    );
    String? paymentHash;
    String? memo;
    String? descriptionHash;
    String? explicitPayee;
    BigInt? expirySeconds;
    BigInt? minFinalCltvExpiry;
    var hasPaymentSecret = false;
    final fallbacks = <({int version, List<int> payload})>[];
    final routes = <List<Bolt11RouteHop>>[];
    for (var cursor = 7; cursor < signatureStart;) {
      if (signatureStart - cursor < 3) throw malformed;
      final type = _alphabet[words[cursor]];
      final length = words[cursor + 1] * 32 + words[cursor + 2];
      cursor += 3;
      if (cursor + length > signatureStart) throw malformed;
      final field = words.sublist(cursor, cursor + length);
      cursor += length;
      switch (type) {
        case 'p':
          if (length != 52 || paymentHash != null) throw malformed;
          paymentHash = encodeLowerHex(_bytes(field));
        case 's':
          // Accept historical invoices that predate payment secrets; this
          // extractor never routes or pays an invoice.
          if (length != 52 || hasPaymentSecret) throw malformed;
          _bytes(field);
          hasPaymentSecret = true;
        case 'd':
          if (memo != null) throw malformed;
          try {
            memo = sanitizeNote(utf8.decode(_bytes(field)));
          } on FormatException {
            throw malformed;
          }
        case 'h':
          if (length != 52 || descriptionHash != null) throw malformed;
          descriptionHash = encodeLowerHex(_bytes(field));
        case 'x':
          expirySeconds ??= _integer(field);
        case 'n':
          if (length != 53 || explicitPayee != null) throw malformed;
          explicitPayee = encodeLowerHex(_bytes(field));
        case 'c':
          minFinalCltvExpiry ??= _integer(field);
        case 'f':
          if (field.isEmpty) throw malformed;
          final version = field.first;
          if (version > 18) continue;
          final payload = _bytes(field.sublist(1));
          if ((version >= 17 && payload.length != 20) ||
              (version < 17 && (payload.length < 2 || payload.length > 40)) ||
              (version == 0 && payload.length != 20 && payload.length != 32)) {
            throw malformed;
          }
          fallbacks.add((
            version: version,
            payload: List.unmodifiable(payload),
          ));
        case 'r':
          final bytes = _bytes(field);
          if (bytes.isEmpty || bytes.length % 51 != 0) throw malformed;
          final hops = <Bolt11RouteHop>[];
          for (var offset = 0; offset < bytes.length; offset += 51) {
            hops.add(
              Bolt11RouteHop._(
                Uint8List.sublistView(bytes, offset, offset + 51),
              ),
            );
          }
          routes.add(List.unmodifiable(hops));
      }
    }
    if (paymentHash == null || (memo == null) == (descriptionHash == null)) {
      throw malformed;
    }
    final signature = _bytes(words.sublist(signatureStart, words.length - 6));
    final r = _integer(Uint8List.sublistView(signature, 0, 32), radix: 256);
    final s = _integer(Uint8List.sublistView(signature, 32, 64), radix: 256);
    if (signature.last > 3 ||
        r == BigInt.zero ||
        r >= _curveOrder ||
        s == BigInt.zero ||
        s >= _curveOrder ||
        (explicitPayee != null && s > _curveOrder >> 1)) {
      throw badSignature;
    }
    final digest = sha256.convert([
      ...utf8.encode(hrp),
      ..._bytes(words.sublist(0, signatureStart), pad: true),
    ]);
    final recovered = const Secp256k1Adapter().recoverCompactEcdsaPubkey(
      messageHash32: Uint8List.fromList(digest.bytes),
      signature64: Uint8List.sublistView(signature, 0, 64),
      recoveryId: signature.last,
    );
    if (recovered == null) throw badSignature;
    final payee = encodeLowerHex(recovered);
    if (explicitPayee != null && explicitPayee != payee) throw badSignature;
    return Bolt11Invoice._(
      network: network,
      amountMsat: amountMsat,
      timestampUtc: timestamp,
      sanitizedMemo: memo ?? '',
      paymentHash: paymentHash,
      descriptionHash: descriptionHash,
      payeePubkeyHex: payee,
      expirySeconds: expirySeconds ?? BigInt.from(3600),
      minFinalCltvExpiry: minFinalCltvExpiry,
      fallbackAddresses: List.unmodifiable(fallbacks),
      routeHints: List.unmodifiable(routes),
    );
  }
}

final class Bolt11RouteHop {
  Bolt11RouteHop._(Uint8List bytes)
    : pubkeyHex = encodeLowerHex(Uint8List.sublistView(bytes, 0, 33)),
      shortChannelId = _integer(bytes.sublist(33, 41), radix: 256),
      feeBaseMsat = _integer(bytes.sublist(41, 45), radix: 256).toInt(),
      feeProportionalMillionths = _integer(
        bytes.sublist(45, 49),
        radix: 256,
      ).toInt(),
      cltvExpiryDelta = bytes[49] * 256 + bytes[50];
  final String pubkeyHex;
  final BigInt shortChannelId;
  final int feeBaseMsat;
  final int feeProportionalMillionths;
  final int cltvExpiryDelta;
}

final class Bolt11PasteResult {
  const Bolt11PasteResult._(
    this.status, {
    this.amountMsat,
    this.timestampUtc,
    this.sanitizedMemo,
    this.paymentHash,
    this.payeePubkeyHex,
  });

  factory Bolt11PasteResult._fromInvoice(
    Bolt11PasteStatus status,
    Bolt11Invoice invoice,
  ) => Bolt11PasteResult._(
    status,
    amountMsat: invoice.amountMsat,
    timestampUtc: invoice.timestampUtc,
    sanitizedMemo: invoice.sanitizedMemo,
    paymentHash: invoice.paymentHash,
    payeePubkeyHex: invoice.payeePubkeyHex,
  );

  final Bolt11PasteStatus status;
  final BigInt? amountMsat;
  final DateTime? timestampUtc;
  final String? sanitizedMemo;
  final String? paymentHash;
  final String? payeePubkeyHex;
  BigInt? get suggestedSats => switch (amountMsat) {
    final amount? => (amount + BigInt.from(999)) ~/ BigInt.from(1000),
    null => null,
  };
}

final class Bolt11PasteExtractor {
  const Bolt11PasteExtractor();

  Bolt11PasteResult extract(
    String pastedText, {
    required DateTime now,
    BitcoinNetwork expectedNetwork = BitcoinNetwork.mainnet,
    Set<String> existingPaymentHashes = const {},
  }) {
    var input = pastedText.trim();
    if (input.toLowerCase().startsWith('lightning:')) {
      input = input.substring('lightning:'.length);
    }
    final Bolt11Invoice invoice;
    try {
      invoice = Bolt11Invoice.decode(input);
    } on Bolt11Exception catch (error) {
      return Bolt11PasteResult._(error.status);
    }
    if (invoice.network != expectedNetwork) {
      return const Bolt11PasteResult._(Bolt11PasteStatus.testNetworkRejected);
    }
    if (existingPaymentHashes.contains(invoice.paymentHash)) {
      return const Bolt11PasteResult._(Bolt11PasteStatus.duplicateHash);
    }
    if (invoice.amountMsat == null) {
      return Bolt11PasteResult._fromInvoice(
        Bolt11PasteStatus.amountless,
        invoice,
      );
    }
    return Bolt11PasteResult._fromInvoice(
      invoice.isExpiredAt(now)
          ? Bolt11PasteStatus.expiredPastReceipt
          : Bolt11PasteStatus.valid,
      invoice,
    );
  }
}

BigInt? _amount(String? digits, String? unit) {
  const malformed = Bolt11Exception(Bolt11PasteStatus.malformed);
  if (digits == null) {
    if (unit != null) throw malformed;
    return null;
  }
  final amount = BigInt.parse(digits);
  if (amount <= BigInt.zero) throw malformed;
  if (unit == 'p') {
    final ten = BigInt.from(10);
    if (amount % ten != BigInt.zero) throw malformed;
    return amount ~/ ten;
  }
  return amount *
      BigInt.from(switch (unit) {
        'n' => 100,
        'u' => 100000,
        'm' => 100000000,
        _ => 100000000000,
      });
}

BigInt _integer(Iterable<int> words, {int radix = 32}) {
  final base = BigInt.from(radix);
  return words.fold(BigInt.zero, (a, b) => a * base + BigInt.from(b));
}

Uint8List _bytes(List<int> words, {bool pad = false}) {
  final bytes = Uint8List((words.length * 5 + (pad ? 7 : 0)) ~/ 8);
  var buffer = 0;
  var bits = 0;
  var offset = 0;
  for (final word in words) {
    buffer = (buffer << 5) | word;
    bits += 5;
    if (bits >= 8) {
      bits -= 8;
      bytes[offset++] = buffer >> bits;
      buffer &= (1 << bits) - 1;
    }
  }
  if (pad && bits != 0) {
    bytes[offset] = buffer << (8 - bits);
  } else if (!pad && (bits >= 5 || buffer != 0)) {
    throw const Bolt11Exception(Bolt11PasteStatus.malformed);
  }
  return bytes;
}

int _polymod(String hrp, List<int> words) {
  var checksum = 1;
  for (final word in [
    ...hrp.codeUnits.map((unit) => unit >> 5),
    0,
    ...hrp.codeUnits.map((unit) => unit & 31),
    ...words,
  ]) {
    final top = checksum >> 25;
    checksum = ((checksum & 0x1ffffff) << 5) ^ word;
    for (var i = 0; i < _generators.length; i++) {
      if ((top >> i) & 1 == 1) checksum ^= _generators[i];
    }
  }
  return checksum;
}
