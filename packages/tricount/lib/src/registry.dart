part of 'api.dart';

const _maxRows = 10000;
const _maxMembers = 64;
const _textLimit = 256;
const _idLimit = 128;

/// Parses an unwrapped registry document with no network or persistence.
/// Native platforms parse on a cancellable worker isolate.
Future<TricountPreview> parseTricountRegistry(
  List<int> bytes, {
  TricountCancellation? cancellation,
}) async {
  if (bytes.length > _registryBytes) {
    throw const TricountException(TricountFailure.tooLarge);
  }
  final operation = _Operation(cancellation, null);
  try {
    final preview = await operation.run(
      () => runWorker(_parse, (
        bytes,
        false,
        const <String>[],
      ), operation.abort.future),
    );
    operation.check();
    return preview;
  } on TricountException {
    operation.check();
    rethrow;
  } on Object {
    _badRegistry();
  } finally {
    operation.dispose();
  }
}

Never _badRegistry() =>
    throw const TricountException(TricountFailure.unreadableFormat);

TricountPreview _parse((List<int>, bool, List<String>) input) {
  try {
    final (bytes, wrapped, capabilities) = input;
    final document = decodeTricountObject(bytes);
    if (!wrapped) return _registry(document, const []);
    return switch (document['Response']) {
      [{'Registry': final JsonMap registry}] => _registry(
        registry,
        capabilities,
      ),
      _ => _badRegistry(),
    };
  } on TricountException {
    rethrow;
  } on Object {
    _badRegistry();
  }
}

final _fiatCodes = {
  for (final currency in Currency.values)
    if (currency != Currency.sats) currency.code: currency,
};

TricountPreview _registry(JsonMap document, List<String> capabilities) {
  final code = _text(document['currency'], limit: 16);
  final (title, titleAdjusted) = _displayText(
    document['title'],
    'Tricount',
    capabilities,
  );
  final registry = _identity(document);
  final memberships = document['memberships'];
  final entries = document['all_registry_entry'];
  if (code == null ||
      registry == null ||
      memberships is! List<Object?> ||
      memberships.isEmpty ||
      entries is! List<Object?>) {
    _badRegistry();
  }
  final currency = _fiatCodes[code];
  if (currency == null) {
    throw const TricountException(TricountFailure.unsupportedCurrency);
  }
  if (memberships.length > _maxMembers || entries.length > _maxRows) {
    throw const TricountException(TricountFailure.tooLarge);
  }

  final members = <String, TricountMember>{};
  final memberUuids = <String, String>{};
  final seenMemberUuids = <String>{};
  for (final raw in memberships) {
    final member = _unwrap(raw, 'RegistryMembershipNonUser');
    final identity = _identity(member);
    final (name, adjusted) = _displayText(
      switch (member?['alias']) {
        {'display_name': final Object? name} => name,
        _ => null,
      },
      '—',
      capabilities,
    );
    final status = _text(member?['status'], limit: 32);
    if (identity == null ||
        status == null ||
        status.isEmpty ||
        memberUuids.containsKey(identity.$1) ||
        !seenMemberUuids.add(identity.$2)) {
      _badRegistry();
    }
    final (id, uuid) = identity;
    memberUuids[id] = uuid;
    members[id] = TricountMember._(id, name, status == 'ACTIVE', adjusted);
  }

  // Do not let source order choose a winner between contested row identities.
  final rawRows = entries.map((row) => _unwrap(row, 'RegistryEntry')).toList();
  final seenIds = <String>{};
  final seenUuids = <String>{};
  final duplicateIds = <String>{};
  final duplicateUuids = <String>{};
  for (final row in rawRows) {
    if (_sourceId(row?['id']) case final id? when !seenIds.add(id)) {
      duplicateIds.add(id);
    }
    if (_uuidText(row?['uuid']) case final uuid? when !seenUuids.add(uuid)) {
      duplicateUuids.add(uuid);
    }
  }

  final rows = <TricountRow>[];
  final skipped = <TricountSkippedRow>[];
  final balances = {for (final id in members.keys) id: BigInt.zero};
  for (final (index, raw) in rawRows.indexed) {
    final identity = _identity(raw);
    final (title, adjusted) = _displayText(
      raw?['description'],
      '',
      capabilities,
    );
    final date = _date(_text(raw?['date'], limit: 64));
    try {
      if (raw == null || identity == null) {
        throw TricountSkipReason.invalidStructure;
      }
      if (duplicateIds.contains(identity.$1) ||
          duplicateUuids.contains(identity.$2)) {
        throw TricountSkipReason.duplicateIdentity;
      }
      if (raw['status'] != 'ACTIVE') throw TricountSkipReason.inactive;
      if (date == null) throw TricountSkipReason.invalidDate;
      final row = _row(
        raw,
        identity.$1,
        title,
        adjusted,
        date,
        currency,
        memberUuids,
        capabilities,
      );
      rows.add(row);
      final income = row.kind == TricountRowKind.income;
      balances[row.payerId] =
          balances[row.payerId]! + (income ? -row.amount : row.amount);
      for (final share in row.shares.entries) {
        balances[share.key] =
            balances[share.key]! + (income ? share.value : -share.value);
      }
    } on TricountSkipReason catch (reason) {
      skipped.add(
        TricountSkippedRow._(
          index + 1,
          reason,
          title: title.isEmpty ? null : title,
          date: date,
          currency: _amountCurrency(raw?['amount']),
        ),
      );
    }
  }
  return TricountPreview._(
    title: title,
    titleAdjusted: titleAdjusted,
    currency: currency,
    registryId: registry.$2,
    members: members,
    rows: rows,
    skipped: skipped,
    balances: balances,
  );
}

TricountRow _row(
  JsonMap row,
  String id,
  String title,
  bool labelAdjusted,
  TricountDate date,
  Currency currency,
  Map<String, String> members,
  List<String> capabilities,
) {
  if (_text(row['type'], limit: 32) == null ||
      _text(row['category'], limit: 64) == null) {
    throw TricountSkipReason.invalidText;
  }
  final source = row['type_transaction'];
  final signed = _amount(row['amount'], currency);
  final localCurrency = _amountCurrency(row['amount_local']);
  if (localCurrency == null ||
      (localCurrency != currency && source != 'NORMAL')) {
    throw TricountSkipReason.foreignConversion;
  }
  _validateLocal(row['amount_local'], signed, currency, localCurrency);
  final payer = _memberId(row['membership_owned'], members);
  if (payer == null) throw TricountSkipReason.unknownPayer;
  final raw = row['allocations'];
  if (raw is! List<Object?> || raw.isEmpty || raw.length > members.length) {
    throw TricountSkipReason.invalidAllocation;
  }
  final signedShares = <String, BigInt>{};
  var allRatios = true;
  for (final allocation in raw) {
    if (allocation is! JsonMap) throw TricountSkipReason.invalidAllocation;
    final member = _memberId(allocation['membership'], members);
    final type = allocation['type'];
    final ratio = allocation['share_ratio'];
    if (member == null ||
        signedShares.containsKey(member) ||
        (type != 'AMOUNT' && type != 'RATIO') ||
        (allocation.containsKey('share_ratio') &&
            ratio is! int &&
            !(ratio is JsonNonInteger && ratio.isFinite))) {
      throw TricountSkipReason.invalidAllocation;
    }
    final amount = _amount(allocation['amount'], currency);
    _validateLocal(allocation['amount_local'], amount, currency, localCurrency);
    signedShares[member] = amount;
    allRatios = allRatios && type == 'RATIO';
  }
  final kind = _transaction(
    source,
    signed,
    payer,
    signedShares,
    allRatios: allRatios,
  );
  return TricountRow._(
    id: id,
    title: title,
    labelAdjusted:
        labelAdjusted ||
        (row['category_custom'] != null &&
            _displayText(row['category_custom'], '', capabilities).$2),
    kind: kind,
    category: _category(row['category']),
    date: date,
    amount: signed.abs(),
    payerId: payer,
    shares: signedShares.map((id, value) => MapEntry(id, value.abs())),
  );
}

/// Adopt only the captured settlement and shared-income shapes. Never infer
/// their direction, recipients or amount from labels or exchange rates.
TricountRowKind _transaction(
  Object? source,
  BigInt signed,
  String payer,
  Map<String, BigInt> shares, {
  required bool allRatios,
}) {
  final kind = switch (source) {
    'NORMAL' => TricountRowKind.expense,
    'BALANCE' => TricountRowKind.transfer,
    'INCOME' => TricountRowKind.income,
    _ => throw TricountSkipReason.unsupportedTransaction,
  };
  final income = kind == TricountRowKind.income;
  if (income ? signed <= BigInt.zero : signed >= BigInt.zero) {
    throw TricountSkipReason.invalidAmount;
  }
  if (shares.values.any(
    (value) => income ? value.isNegative : value > BigInt.zero,
  )) {
    throw TricountSkipReason.invalidAllocation;
  }
  if (shares.values.fold(BigInt.zero, (sum, amount) => sum + amount) !=
      signed) {
    throw TricountSkipReason.unbalancedAllocations;
  }
  if (kind == TricountRowKind.transfer) {
    if (shares.length != 2 || shares[payer] != BigInt.zero) {
      throw TricountSkipReason.unconfirmedFormat;
    }
    shares.remove(payer);
  }
  if (income &&
      (!allRatios ||
          shares.length < 2 ||
          !shares.containsKey(payer) ||
          shares.values.any((value) => value == BigInt.zero))) {
    throw TricountSkipReason.unconfirmedFormat;
  }
  return kind;
}

TricountCategory _category(Object? code) => switch (code) {
  'FOOD_AND_DRINK' => TricountCategory.food,
  'ACCOMMODATION' => TricountCategory.lodging,
  'TRANSPORT' => TricountCategory.transport,
  'GROCERIES' => TricountCategory.groceries,
  'ACTIVITY' => TricountCategory.activity,
  'SHOPPING' => TricountCategory.shopping,
  'ENTERTAINMENT' => TricountCategory.entertainment,
  _ => TricountCategory.general,
};

Currency? _amountCurrency(Object? raw) => switch (raw) {
  {'currency': final String code} => _fiatCodes[code],
  _ => null,
};

BigInt _amount(Object? raw, Currency currency) {
  if (raw case {'currency': final String code, 'value': final String text}) {
    final parsed = _fiatCodes[code];
    if (parsed == null) throw TricountSkipReason.unsupportedCurrency;
    if (parsed != currency) throw TricountSkipReason.foreignConversion;
    final value = parseMinorUnits(text, currency.decimals);
    if (value != null) return value;
  }
  throw TricountSkipReason.invalidAmount;
}

void _validateLocal(
  Object? raw,
  BigInt signed,
  Currency groupCurrency,
  Currency localCurrency,
) {
  try {
    final local = _amount(raw, localCurrency);
    // For FX, use the exact CAD/EUR/etc. aggregate and allocations from the
    // provider. The source-currency allocations may round independently.
    if (localCurrency == groupCurrency
        ? local == signed
        : local == BigInt.zero || local.sign == signed.sign) {
      return;
    }
  } on TricountSkipReason {
    // Keep malformed local values distinct from invalid ledger amounts.
  }
  throw TricountSkipReason.foreignConversion;
}

JsonMap? _unwrap(Object? value, String wrapper) =>
    value is JsonMap && value.length == 1 && value[wrapper] is JsonMap
    ? value[wrapper] as JsonMap
    : null;

String? _sourceId(Object? value) =>
    value is int && value >= 0 ? '$value' : null;
final _idPattern = RegExp(r'^[A-Za-z0-9_-]+$');

String? _uuidText(Object? value) {
  if (value is! String || value.length > _idLimit) return null;
  return _idPattern.firstMatch(value)?.end == value.length ? value : null;
}

(String, String)? _identity(JsonMap? value) {
  final id = _sourceId(value?['id']);
  final uuid = _uuidText(value?['uuid']);
  return id != null && uuid != null ? (id, uuid) : null;
}

String? _memberId(Object? wrapped, Map<String, String> members) {
  final ref = _identity(_unwrap(wrapped, 'RegistryMembershipNonUser'));
  return ref != null && members[ref.$1] == ref.$2 ? ref.$1 : null;
}

String? _text(Object? value, {int limit = _textLimit}) {
  if (value is! String || value.length > limit) return null;
  for (final rune in value.runes) {
    if (_unsafeRune(rune)) return null;
  }
  return utf8.encode(value).length <= limit ? value : null;
}

bool _unsafeRune(int rune) =>
    rune < 32 ||
    (rune >= 127 && rune <= 159) ||
    (rune >= 0xd800 && rune <= 0xdfff) ||
    rune == 0x061c ||
    rune == 0x200e ||
    rune == 0x200f ||
    (rune >= 0x202a && rune <= 0x202e) ||
    (rune >= 0x2066 && rune <= 0x2069);

(String, bool) _displayText(
  Object? value,
  String fallback,
  List<String> capabilities,
) {
  bool echoes(String label) => capabilities.any(label.contains);
  final neutral = echoes(fallback) ? '—' : fallback;
  if (value is! String) return (neutral, true);
  final safe = StringBuffer();
  var bytes = 0;
  // A provider echo of the access capability is not a publishable label.
  String removeEchoes(String text) {
    for (final capability in capabilities) {
      text = text.replaceAll(capability, '');
    }
    return text;
  }

  final source = removeEchoes(value);
  for (final rune in source.runes) {
    if (_unsafeRune(rune)) continue;
    final width = rune <= 0x7f
        ? 1
        : rune <= 0x7ff
        ? 2
        : rune <= 0xffff
        ? 3
        : 4;
    if (bytes + width > _textLimit) break;
    bytes += width;
    safe.writeCharCode(rune);
  }
  final text = removeEchoes(safe.toString()).trim();
  // Removal, unsafe-rune filtering and trimming can join a second echo.
  // Discard the whole display field after the very last transformation.
  final result = text.isEmpty || echoes(text) ? neutral : text;
  return (result, result != value);
}

final _sourceDate = RegExp(
  r'^(\d{4})-(\d{2})-(\d{2})(?:([ T])(\d{2}):(\d{2}):(\d{2})'
  r'(?:\.\d{1,6})?(Z|[+-]\d{2}:\d{2})?)?$',
);

TricountDate? _date(String? text) {
  if (text == null) return null;
  final match = _sourceDate.firstMatch(text);
  if (match == null || match.end != text.length) return null;
  final year = int.parse(match[1]!);
  final month = int.parse(match[2]!);
  final day = int.parse(match[3]!);
  final calendarDay = DateTime.utc(year, month, day);
  if (calendarDay.year != year ||
      calendarDay.month != month ||
      calendarDay.day != day) {
    return null;
  }
  if (match[4] == null) return TricountDate._(calendarDay);
  if (int.parse(match[5]!) > 23 ||
      int.parse(match[6]!) > 59 ||
      int.parse(match[7]!) > 59) {
    return null;
  }
  final zone = match[8];
  if (zone == null) return TricountDate._(calendarDay);
  if (match[4] != 'T' ||
      (zone != 'Z' &&
          (int.parse(zone.substring(1, 3)) > 23 ||
              int.parse(zone.substring(4, 6)) > 59))) {
    return null;
  }
  final instant = DateTime.tryParse(text)?.toUtc();
  return instant == null
      ? null
      : TricountDate._(calendarDay, instantUtc: instant);
}
