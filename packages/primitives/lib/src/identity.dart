import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'wire.dart';

/// Immutable 32-byte value. This type does not manage secrets.
final class Bytes32 implements Comparable<Bytes32> {
  Bytes32(Uint8List bytes) : _hex = _checkedHex(bytes);
  Bytes32._(this._hex);
  factory Bytes32.fromHex(String source) {
    decodeLowerHex(source, length: 32);
    return Bytes32._(source);
  }
  factory Bytes32.fromBase64Url(String source) =>
      Bytes32(decodeBase64Url(source, length: 32));
  factory Bytes32.sha256(List<int> canonicalPublicBytes) =>
      Bytes32._(sha256.convert(canonicalPublicBytes).toString());

  final String _hex;
  Uint8List toBytes() => decodeLowerHex(_hex, length: 32);
  String toHex() => _hex;
  String toBase64Url() => encodeBase64Url(toBytes());
  @override
  int compareTo(Bytes32 other) => _hex.compareTo(other._hex);
  @override
  bool operator ==(Object other) => other is Bytes32 && other._hex == _hex;
  @override
  int get hashCode => _hex.hashCode;
  @override
  String toString() => _hex;
}

String _checkedHex(Uint8List bytes) {
  if (bytes.length != 32) throw ArgumentError('Expected 32 bytes');
  return encodeLowerHex(bytes);
}

final class GroupId implements Comparable<GroupId> {
  const GroupId(this.bytes);
  GroupId.fromHex(String source) : this(Bytes32.fromHex(source));
  GroupId.hash(List<int> canonicalGenesisCore)
    : this(Bytes32.sha256(canonicalGenesisCore));
  final Bytes32 bytes;
  String toHex() => bytes.toHex();
  @override
  int compareTo(GroupId other) => bytes.compareTo(other.bytes);
  @override
  bool operator ==(Object other) => other is GroupId && other.bytes == bytes;
  @override
  int get hashCode => bytes.hashCode;
  @override
  String toString() => toHex();
}

final class OpId implements Comparable<OpId> {
  const OpId(this.bytes);
  OpId.fromHex(String source) : this(Bytes32.fromHex(source));
  OpId.hash(List<int> canonicalCore) : this(Bytes32.sha256(canonicalCore));
  final Bytes32 bytes;
  String toHex() => bytes.toHex();
  @override
  int compareTo(OpId other) => bytes.compareTo(other.bytes);
  @override
  bool operator ==(Object other) => other is OpId && other.bytes == bytes;
  @override
  int get hashCode => bytes.hashCode;
  @override
  String toString() => toHex();
}

final class MemberId implements Comparable<MemberId> {
  factory MemberId(String value) {
    if (_pattern.firstMatch(value)?.end != value.length) {
      throw const FormatException('Expected a canonical member ID');
    }
    return MemberId._(value, BigInt.parse(value.substring(1)));
  }
  const MemberId._(this.value, this.index);
  static final _pattern = RegExp(r'^m(0|[1-9][0-9]*)$');
  static final _slots = BigInt.from(8);
  final String value;
  final BigInt index;
  int get hueSlot => (index % _slots).toInt();
  int get patternSlot => ((index + index ~/ _slots) % _slots).toInt();
  @override
  int compareTo(MemberId other) => index.compareTo(other.index);
  @override
  bool operator ==(Object other) => other is MemberId && other.value == value;
  @override
  int get hashCode => value.hashCode;
  @override
  String toString() => value;
}

final class MemberCharterEntry {
  MemberCharterEntry({
    required this.id,
    this.defaultWeight = 1,
    this.localDisplayName,
  }) {
    if (defaultWeight < 1) {
      throw ArgumentError('Default weight must be positive');
    }
    Int64Wire.fromInt(defaultWeight);
  }
  final MemberId id;
  final int defaultWeight;
  final String? localDisplayName;
}
