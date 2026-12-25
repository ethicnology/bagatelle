import 'dart:convert';
import 'dart:typed_data';

const _hexAlphabet = '0123456789abcdef';
final _canonicalInt = RegExp(r'^(?:0|-?[1-9][0-9]*)$');
final _base64UrlAlphabet = RegExp(r'^[A-Za-z0-9_-]*$');
final _minInt64 = -(BigInt.one << 63);
final _maxInt64 = (BigInt.one << 63) - BigInt.one;
final _maxSafeInt = BigInt.from(9007199254740991);
const _web = bool.fromEnvironment('dart.library.js_interop');

/// Signed 64-bit amounts travel as canonical ASCII, never as JSON numbers.
abstract final class Int64Wire {
  static BigInt parse(String source) {
    if (source.length > 20 || !_matches(_canonicalInt, source)) {
      throw const FormatException(
        'Expected a canonical signed decimal integer',
      );
    }
    return check(BigInt.parse(source));
  }

  static String encode(BigInt value) => check(value).toString();

  static BigInt check(BigInt value) {
    if (value < _minInt64 || value > _maxInt64) {
      throw RangeError('Value is outside the signed 64-bit wire range');
    }
    return value;
  }

  /// On Web an int outside the safe range may already have lost precision.
  static BigInt fromInt(int value) {
    if (_web && (value < -9007199254740991 || value > 9007199254740991)) {
      throw RangeError('Use BigInt or canonical ASCII for large Web integers');
    }
    return check(BigInt.from(value));
  }

  static int toInt(BigInt value) {
    check(value);
    if (_web && value.abs() > _maxSafeInt) {
      throw RangeError('Use the BigInt result for large Web integers');
    }
    return value.toInt();
  }
}

String encodeLowerHex(Uint8List bytes) =>
    [for (final b in bytes) '${_hexAlphabet[b >> 4]}${_hexAlphabet[b & 15]}']
        .join();

Uint8List decodeLowerHex(String source, {required int length}) {
  if (length < 0 || source.length != length * 2) {
    throw const FormatException('Unexpected hex length');
  }
  final bytes = Uint8List(length);
  for (var i = 0; i < length; i++) {
    final hi = _nibble(source.codeUnitAt(i * 2));
    final lo = _nibble(source.codeUnitAt(i * 2 + 1));
    bytes[i] = (hi << 4) | lo;
  }
  return bytes;
}

int _nibble(int c) {
  if (c >= 48 && c <= 57) return c - 48;
  if (c >= 97 && c <= 102) return c - 87;
  throw const FormatException('Expected lowercase ASCII hex');
}

String encodeBase64Url(Uint8List bytes) =>
    base64Url.encode(bytes).split('=').first;

Uint8List decodeBase64Url(String source, {required int length}) {
  if (length < 0 ||
      source.length != (length * 8 + 5) ~/ 6 ||
      !_matches(_base64UrlAlphabet, source)) {
    throw const FormatException('Expected fixed-length unpadded base64url');
  }
  final bytes = base64Url.decode(base64Url.normalize(source));
  if (bytes.length != length || encodeBase64Url(bytes) != source) {
    throw const FormatException('Noncanonical base64url');
  }
  return bytes;
}

bool _matches(RegExp pattern, String source) =>
    pattern.firstMatch(source)?.end == source.length;
