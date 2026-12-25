import 'dart:convert';

import 'identity.dart';
import 'wire.dart';

/// Deterministic largest-remainder allocation for a nonnegative amount.
abstract final class HamiltonAllocator {
  static Map<MemberId, int> allocate({
    required String scopeId,
    required int total,
    required Iterable<(MemberId, int)> weights,
  }) => allocateExact(
    scopeId: scopeId,
    total: Int64Wire.fromInt(total),
    weights: weights,
  ).map((id, value) => MapEntry(id, Int64Wire.toInt(value)));

  static Map<MemberId, BigInt> allocateExact({
    required String scopeId,
    required BigInt total,
    required Iterable<(MemberId, int)> weights,
  }) {
    Int64Wire.check(total);
    if (total.isNegative || scopeId.isEmpty) {
      throw ArgumentError('Expected nonnegative total and a nonempty scope');
    }
    final byMember = <MemberId, BigInt>{};
    var sumWeights = BigInt.zero;
    for (final (member, weight) in weights) {
      if (weight < 1 || byMember.containsKey(member)) {
        throw ArgumentError('Members must be unique and weights positive');
      }
      final exactWeight = Int64Wire.fromInt(weight);
      byMember[member] = exactWeight;
      sumWeights += exactWeight;
    }
    if (byMember.isEmpty) {
      throw ArgumentError('At least one member is required');
    }

    var leftover = total;
    final ranked = <(MemberId, BigInt, Bytes32)>[];
    final shares = <MemberId, BigInt>{};
    for (final member in byMember.keys.toList()..sort()) {
      final product = total * byMember[member]!;
      final share = product ~/ sumWeights;
      leftover -= share;
      shares[member] = share;
      ranked.add((
        member,
        product % sumWeights,
        Bytes32.sha256(utf8.encode('$scopeId:$member')),
      ));
    }
    ranked.sort((a, b) {
      final byRemainder = b.$2.compareTo(a.$2);
      if (byRemainder != 0) return byRemainder;
      final byHash = a.$3.compareTo(b.$3);
      return byHash == 0 ? a.$1.compareTo(b.$1) : byHash;
    });
    // Leftover is strictly smaller than the number of ranked members.
    for (var i = 0; i < leftover.toInt(); i++) {
      final member = ranked[i].$1;
      shares[member] = shares[member]! + BigInt.one;
    }
    return Map.unmodifiable(shares);
  }
}
