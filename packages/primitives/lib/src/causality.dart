import 'dart:convert';
import 'dart:typed_data';

import 'identity.dart';

/// Hybrid logical clock whose physical component stores only UTC minutes.
final class CoarseHlc implements Comparable<CoarseHlc> {
  CoarseHlc(this.physicalUtcMinute, this.logical) {
    if (physicalUtcMinute > _safe ||
        physicalUtcMinute < -_safe ||
        logical < 0 ||
        logical > _safe) {
      throw RangeError('HLC components exceed the exact range');
    }
  }
  static const _safe = 9007199254740991;
  final int physicalUtcMinute;
  final int logical;

  static int utcMinute(DateTime time) {
    final ms = time.millisecondsSinceEpoch;
    return ms ~/ 60000 - (ms < 0 && ms.remainder(60000) != 0 ? 1 : 0);
  }

  CoarseHlc tick(int nowUtcMinute) {
    if (nowUtcMinute > physicalUtcMinute) return CoarseHlc(nowUtcMinute, 0);
    return CoarseHlc(physicalUtcMinute, logical + 1);
  }

  CoarseHlc receive(CoarseHlc remote, int nowUtcMinute) {
    final clock = compareTo(remote) >= 0 ? this : remote;
    return clock.tick(nowUtcMinute);
  }

  @override
  int compareTo(CoarseHlc other) {
    final byMinute = physicalUtcMinute.compareTo(other.physicalUtcMinute);
    return byMinute == 0 ? logical.compareTo(other.logical) : byMinute;
  }

  int compareOp(OpId opId, CoarseHlc other, OpId otherOpId) {
    final byClock = compareTo(other);
    return byClock == 0 ? opId.compareTo(otherOpId) : byClock;
  }

  @override
  bool operator ==(Object other) => other is CoarseHlc && compareTo(other) == 0;
  @override
  int get hashCode => Object.hash(physicalUtcMinute, logical);
}

enum CommitmentFieldId {
  label(1),
  onChainRef(2),
  externalRef(3),
  memberAlias(4);

  const CommitmentFieldId(this.wireId);
  final int wireId;
}

final _commitmentDomain = utf8.encode('bagatelle.commit.v1');

/// Prefixes exact value bytes with the version, field ID, and u32be length.
Uint8List commitmentPayload(CommitmentFieldId field, Uint8List valueBytes) {
  if (valueBytes.length > 0xffffffff) {
    throw RangeError('Commitment value is too long');
  }
  final length = ByteData(4)..setUint32(0, valueBytes.length);
  return (BytesBuilder(copy: false)
        ..add(_commitmentDomain)
        ..addByte(field.wireId)
        ..add(length.buffer.asUint8List())
        ..add(valueBytes))
      .toBytes();
}
