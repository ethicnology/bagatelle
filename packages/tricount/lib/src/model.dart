part of 'api.dart';

enum TricountRowKind { expense, transfer, income }

enum TricountCategory {
  general,
  food,
  lodging,
  transport,
  groceries,
  activity,
  shopping,
  entertainment,
}

enum TricountSkipReason {
  invalidStructure,
  duplicateIdentity,
  inactive,
  unconfirmedFormat,
  unsupportedTransaction,
  invalidText,
  invalidDate,
  invalidAmount,
  unsupportedCurrency,
  foreignConversion,
  unknownPayer,
  invalidAllocation,
  unbalancedAllocations,
}

final class TricountMember {
  const TricountMember._(this.id, this.name, this.isActive, this.nameAdjusted);

  final String id;
  final String name;
  final bool isActive;
  final bool nameAdjusted;
}

/// An unzoned source date retains its calendar day, without an invented time.
final class TricountDate {
  const TricountDate._(this.calendarDay, {this.instantUtc});

  /// Midnight UTC is a representation of the source calendar day only.
  final DateTime calendarDay;
  final DateTime? instantUtc;

  bool get isDayOnly => instantUtc == null;
}

final class TricountRow {
  TricountRow._({
    required this.id,
    required this.title,
    required this.labelAdjusted,
    required this.kind,
    required this.category,
    required this.date,
    required this.amount,
    required this.payerId,
    required Map<String, BigInt> shares,
  }) : shares = Map.unmodifiable(shares);

  final String id;
  final String title;
  final bool labelAdjusted;
  final TricountRowKind kind;
  final TricountCategory category;
  final TricountDate date;

  /// Positive minor units. In an income row [payerId] receives this amount.
  final BigInt amount;
  final String payerId;

  /// Exact nonnegative minor units by membership ID, summing to [amount].
  /// For transfers this map contains just the recipient.
  final Map<String, BigInt> shares;
}

final class TricountSkippedRow {
  const TricountSkippedRow._(
    this.sourceIndex,
    this.reason, {
    this.title,
    this.date,
    this.currency,
  });

  /// One-based position in the source list.
  final int sourceIndex;
  final TricountSkipReason reason;
  final String? title;
  final TricountDate? date;
  final Currency? currency;
}

/// Sensitive transient data, not authenticated history or a persistence API.
final class TricountPreview {
  TricountPreview._({
    required this.title,
    required this.titleAdjusted,
    required this.currency,
    required this.registryId,
    required Map<String, TricountMember> members,
    required List<TricountRow> rows,
    required List<TricountSkippedRow> skipped,
    required Map<String, BigInt> balances,
  }) : members = Map.unmodifiable(members),
       rows = List.unmodifiable(rows),
       skipped = List.unmodifiable(skipped),
       balances = Map.unmodifiable(balances);

  final String title;
  final bool titleAdjusted;
  final Currency currency;

  /// The source registry UUID, not the share token.
  final String registryId;
  final Map<String, TricountMember> members;
  final List<TricountRow> rows;
  final List<TricountSkippedRow> skipped;

  /// Signed net minor units by membership ID. Positive means owed money.
  /// Only accepted rows contribute, and the sum is exactly zero.
  final Map<String, BigInt> balances;

  bool get hasSkippedRows => skipped.isNotEmpty;
}
