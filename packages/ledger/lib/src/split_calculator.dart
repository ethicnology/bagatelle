import 'package:primitives/primitives.dart';

import 'ledger_op.dart';

enum SplitMode { equal, parts, exactAmounts, percentages }

/// Compiles UI inputs into canonical expense shares without floating point.
abstract final class SplitCalculator {
  static List<ExpenseShareSpec> compileShares({
    required SplitMode mode,
    required BigInt totalAmount,
    required List<MemberId> orderedMembers,
    Set<MemberId>? included,
    Map<MemberId, int>? partsByMember,
    Map<MemberId, BigInt>? exactByMember,
    Map<MemberId, int>? basisPointsByMember,
  }) {
    _checkTotal(totalAmount);
    final known = orderedMembers.toSet();
    if (known.length != orderedMembers.length ||
        (included != null && !known.containsAll(included))) {
      throw ArgumentError('Expected distinct, known split members');
    }
    final members = orderedMembers.where(
      (id) => included?.contains(id) ?? true,
    );
    if (members.isEmpty) {
      throw ArgumentError('Select at least one split member');
    }

    T value<T>(Map<MemberId, T>? values, MemberId id) =>
        values?[id] ??
        (throw ArgumentError('Missing split value for a member'));

    final values = switch (mode) {
      SplitMode.equal => const <MemberId, Object>{},
      SplitMode.parts => partsByMember,
      SplitMode.exactAmounts => exactByMember,
      SplitMode.percentages => basisPointsByMember,
    };
    if (values != null && !known.containsAll(values.keys)) {
      throw ArgumentError('Unknown member in split values');
    }
    var points = 0;
    final shares = [
      for (final id in members)
        switch (mode) {
          SplitMode.equal => ExpenseShareSpec(memberId: id),
          SplitMode.parts => ExpenseShareSpec(
            memberId: id,
            weight: value(partsByMember, id),
          ),
          SplitMode.exactAmounts => ExpenseShareSpec(
            memberId: id,
            exactShareOverride: value(exactByMember, id),
          ),
          SplitMode.percentages => ExpenseShareSpec(
            memberId: id,
            weight: _basisPoints(value(basisPointsByMember, id)),
          ),
        },
    ];
    if (mode == SplitMode.percentages) {
      for (final share in shares) {
        points += share.weight;
        if (points > 10000) break;
      }
      if (points != 10000) {
        throw ArgumentError('Percentages must add up to 10000 basis points');
      }
    }
    if (mode == SplitMode.exactAmounts &&
        remainingToAllocate(
              totalAmount: totalAmount,
              exactByMember: exactByMember!,
              included: members.toSet(),
            ) !=
            BigInt.zero) {
      throw ArgumentError('Exact shares must add up to the expense total');
    }
    return List.unmodifiable(shares);
  }

  /// Negative if the draft exact amounts exceed the total.
  static BigInt remainingToAllocate({
    required BigInt totalAmount,
    required Map<MemberId, BigInt> exactByMember,
    Set<MemberId>? included,
  }) => exactByMember.entries.fold(totalAmount, (left, entry) {
    if (included != null && !included.contains(entry.key)) return left;
    if (Int64Wire.check(entry.value).isNegative) {
      throw ArgumentError('An exact share cannot be negative');
    }
    return left - entry.value;
  });

  /// Pass the effective operation ID in hex to match the ledger's tie-break.
  /// With an explicit fiat pocket under the sats standard, requires a finalized
  /// purchase-time rate and returns sats rather than the original minor units.
  static Map<MemberId, BigInt> previewMemberAmounts({
    required String allocationScopeId,
    required BigInt totalAmount,
    required List<ExpenseShareSpec> participants,
    Pocket? expensePocket,
    AccountingPolicy policy = AccountingPolicy.twoPocketFiatPreserved,
    RateSnapshot? t0Rate,
  }) {
    _checkTotal(totalAmount);
    if (participants.isEmpty ||
        participants.map((share) => share.memberId).toSet().length !=
            participants.length) {
      throw ArgumentError('Expected distinct, nonempty split members');
    }
    final ordered = participants.toList()
      ..sort((a, b) => a.memberId.compareTo(b.memberId));
    if (policy == AccountingPolicy.satsStandardAtT0 &&
        expensePocket != null &&
        expensePocket != Pocket.sats) {
      if (t0Rate == null ||
          t0Rate.finality != RateFinality.finalized ||
          t0Rate.forexLeg.pair != 'USD/${expensePocket.currency.code}') {
        throw ArgumentError(
          'A matching finalized purchase-time rate is required',
        );
      }
      return _allocate(
        allocationScopeId,
        totalAmount,
        ordered,
        (value) => t0Rate.fiatMinorToSatsExact(
          value,
          fiatDecimals: expensePocket.decimals,
        ),
      );
    }
    return _allocate(allocationScopeId, totalAmount, ordered, (value) => value);
  }
}

void _checkTotal(BigInt total) {
  if (Int64Wire.check(total) <= BigInt.zero) {
    throw ArgumentError('Expected a positive expense total');
  }
}

int _basisPoints(int points) {
  if (points < 1 || points > 10000) {
    throw ArgumentError('Expected 1 to 10000 basis points per included member');
  }
  return points;
}

Map<MemberId, BigInt> _allocate(
  String scopeId,
  BigInt amount,
  List<ExpenseShareSpec> participants,
  BigInt Function(BigInt) convert,
) {
  var exactSum = BigInt.zero;
  var allocated = BigInt.zero;
  final total = convert(amount);
  final shares = <MemberId, BigInt>{};
  final flexible = <(MemberId, int)>[];
  for (final share in participants) {
    final fixed = share.exactShareOverride;
    if (fixed == null) {
      flexible.add((share.memberId, share.weight));
    } else {
      exactSum += fixed;
      if (exactSum > amount) {
        throw ArgumentError('Exact shares exceed the expense total');
      }
      // Cumulative rounding prevents independent conversions from drifting.
      final converted = convert(exactSum);
      shares[share.memberId] = converted - allocated;
      allocated = converted;
    }
  }
  if (flexible.isEmpty) {
    if (exactSum != amount) {
      throw ArgumentError('Exact shares do not match the expense total');
    }
  } else {
    shares.addAll(
      HamiltonAllocator.allocateExact(
        scopeId: scopeId,
        total: total - allocated,
        weights: flexible,
      ),
    );
  }
  return Map.unmodifiable(shares);
}
