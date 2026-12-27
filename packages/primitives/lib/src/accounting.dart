import 'package:decimal/decimal.dart';
import 'package:rational/rational.dart';

import 'wire.dart';

enum Currency {
  sats('BTC', 0),
  eur('EUR', 2),
  usd('USD', 2),
  cad('CAD', 2),
  chf('CHF', 2),
  gbp('GBP', 2),
  crc('CRC', 2),
  jpy('JPY', 0),
  mxn('MXN', 2),
  brl('BRL', 2),
  aud('AUD', 2),
  nzd('NZD', 2),
  cny('CNY', 2),
  krw('KRW', 0),
  vnd('VND', 0),
  inr('INR', 2),
  ars('ARS', 2),
  clp('CLP', 0),
  cop('COP', 2),
  sek('SEK', 2),
  nok('NOK', 2),
  dkk('DKK', 2),
  pln('PLN', 2),
  czk('CZK', 2),
  huf('HUF', 2),
  isk('ISK', 0),
  sgd('SGD', 2),
  hkd('HKD', 2),
  twd('TWD', 2),
  thb('THB', 2),
  zar('ZAR', 2),
  aed('AED', 2),
  kwd('KWD', 3),
  bhd('BHD', 3),
  omr('OMR', 3),
  tnd('TND', 3);

  const Currency(this.code, this.decimals);
  final String code;
  final int decimals;

  static Currency fromCode(String code) => values.firstWhere(
    (currency) => currency.code == code,
    orElse: () => throw const FormatException('Unsupported currency code'),
  );
}

/// Local display and input preference for Bitcoin amounts.
/// Ledger storage and wire format always use exact integer [BigInt] satoshis.
enum BitcoinUnit { sats, btc }

final BigInt _satsPerBtcBigInt = BigInt.from(100000000);

/// Decimal and grouping separators for supported display locales.
({String decimalSeparator, String groupSeparator}) numberSeparatorsForLocale(
  String languageCode,
) => switch (languageCode.toLowerCase().split(RegExp(r'[-_]')).first) {
  'en' => (decimalSeparator: '.', groupSeparator: ','),
  'es' => (decimalSeparator: ',', groupSeparator: '.'),
  'hy' => (decimalSeparator: ',', groupSeparator: '\u202f'),
  'ru' || 'uk' || 'fr' || _ => (
    decimalSeparator: ',',
    groupSeparator: '\u202f',
  ),
};

String _groupIntegerDigits(String digits, [String separator = '\u202f']) {
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i != 0 && (digits.length - i) % 3 == 0) out.write(separator);
    out.write(digits[i]);
  }
  return out.toString();
}

/// Plain-text satoshi amount with locale-aware digit grouping.
String formatSats(BigInt sats, {String groupSeparator = '\u202f'}) {
  Int64Wire.check(sats);
  final grouped = _groupIntegerDigits(sats.abs().toString(), groupSeparator);
  return '${sats.isNegative ? '-' : ''}$grouped sats';
}

/// Plain-text BTC amount with locale-aware decimal and grouping separators and
/// exact 8 decimal places.
String formatBtc(
  BigInt sats, {
  String decimalSeparator = ',',
  String groupSeparator = '\u202f',
}) {
  Int64Wire.check(sats);
  final abs = sats.abs();
  final whole = abs ~/ _satsPerBtcBigInt;
  final frac = (abs % _satsPerBtcBigInt).toString().padLeft(8, '0');
  final grouped = _groupIntegerDigits(whole.toString(), groupSeparator);
  return '${sats.isNegative ? '-' : ''}$grouped$decimalSeparator$frac BTC';
}

/// Plain-text Bitcoin amount in the requested [unit].
String formatBitcoin(
  BigInt sats,
  BitcoinUnit unit, {
  String decimalSeparator = ',',
  String groupSeparator = '\u202f',
}) => switch (unit) {
  BitcoinUnit.sats => formatSats(sats, groupSeparator: groupSeparator),
  BitcoinUnit.btc => formatBtc(
    sats,
    decimalSeparator: decimalSeparator,
    groupSeparator: groupSeparator,
  ),
};

/// Ungrouped decimal draft for [sats] in BTC mode without trailing zeros.
String formatBtcDraft(BigInt sats, {String decimalSeparator = ','}) {
  Int64Wire.check(sats);
  if (sats == BigInt.zero) return '0';
  final abs = sats.abs();
  final whole = abs ~/ _satsPerBtcBigInt;
  final frac = (abs % _satsPerBtcBigInt)
      .toString()
      .padLeft(8, '0')
      .replaceFirst(RegExp(r'0+$'), '');
  final sign = sats.isNegative ? '-' : '';
  return frac.isEmpty ? '$sign$whole' : '$sign$whole$decimalSeparator$frac';
}

/// Parses an unsigned decimal or integer Bitcoin draft into exact sats.
/// Accepts both `.` and `,` as decimal separators in every locale.
BigInt? parseBitcoinDraft(
  String text,
  BitcoinUnit unit, {
  bool allowZero = false,
}) {
  final normalized = text
      .trim()
      .replaceAll('\u202f', '')
      .replaceAll('\u00a0', '')
      .replaceAll(' ', '')
      .replaceAll('.', ',');
  if (unit == BitcoinUnit.sats) {
    if (!RegExp(r'^\d{1,18}$').hasMatch(normalized)) return null;
    final amount = BigInt.parse(normalized);
    try {
      return amount > BigInt.zero || allowZero ? Int64Wire.check(amount) : null;
    } on ArgumentError {
      return null;
    }
  }
  if (!RegExp(r'^\d{1,11}(,\d{0,8})?$').hasMatch(normalized)) return null;
  final parts = normalized.split(',');
  final whole = BigInt.parse(parts.first);
  final fraction = parts.length == 1 ? '' : parts.last;
  final frac = BigInt.parse(fraction.padRight(8, '0'));
  final amount = whole * _satsPerBtcBigInt + frac;
  try {
    return amount > BigInt.zero || allowZero ? Int64Wire.check(amount) : null;
  } on ArgumentError {
    return null;
  }
}

final class Pocket {
  const Pocket._(this.currency, this.decimals);
  static const sats = Pocket._(Currency.sats, 0);
  factory Pocket.fiat(Currency currency) {
    if (currency == Currency.sats) {
      throw ArgumentError('Expected a fiat currency');
    }
    return Pocket._(currency, currency.decimals);
  }
  final Currency currency;
  final int decimals;
  @override
  bool operator ==(Object other) =>
      other is Pocket &&
      other.currency == currency &&
      other.decimals == decimals;
  @override
  int get hashCode => Object.hash(currency, decimals);
}

enum AccountingPolicy { twoPocketFiatPreserved, satsStandardAtT0 }

enum RateFinality { finalized, provisional }

final class RateLeg {
  RateLeg({
    required this.pair,
    required this.rate,
    required this.source,
    required this.observedAtUtc,
  }) {
    if (_pair.firstMatch(pair)?.end != pair.length ||
        rate.toRational().numerator <= BigInt.zero ||
        source.trim().isEmpty ||
        !observedAtUtc.isUtc) {
      throw ArgumentError(
        'Expected a currency pair, positive rate, source, and UTC timestamp',
      );
    }
  }
  static final _pair = RegExp(r'^[A-Z]{3}/[A-Z]{3}$');
  final String pair;
  final Decimal rate;
  final String source;
  final DateTime observedAtUtc;
}

final class RateSnapshot {
  RateSnapshot({
    required this.btcUsdLeg,
    required this.forexLeg,
    required this.observedAtUtc,
    required this.finality,
  }) {
    if (btcUsdLeg.pair != 'BTC/USD' ||
        !forexLeg.pair.startsWith('USD/') ||
        forexLeg.pair == 'USD/BTC' ||
        !observedAtUtc.isUtc) {
      throw ArgumentError('Expected BTC/USD × USD/fiat and a UTC observation');
    }
  }
  static final _satsPerBtc = Rational(BigInt.from(100000000));
  final RateLeg btcUsdLeg;
  final RateLeg forexLeg;
  final DateTime observedAtUtc;
  final RateFinality finality;
  Rational get btcToFiat =>
      btcUsdLeg.rate.toRational() * forexLeg.rate.toRational();

  int fiatMinorToSatsHalfEven(int minorUnits, {required int fiatDecimals}) =>
      Int64Wire.toInt(
        fiatMinorToSatsExact(
          Int64Wire.fromInt(minorUnits),
          fiatDecimals: fiatDecimals,
        ),
      );

  int satsToFiatMinorHalfEven(int sats, {required int fiatDecimals}) =>
      Int64Wire.toInt(
        satsToFiatMinorExact(
          Int64Wire.fromInt(sats),
          fiatDecimals: fiatDecimals,
        ),
      );

  /// Same conversion with exact inputs and results on all targets.
  BigInt fiatMinorToSatsExact(BigInt minorUnits, {required int fiatDecimals}) =>
      _halfEven(
        Rational(Int64Wire.check(minorUnits)) *
            _satsPerBtc /
            (_minorScale(fiatDecimals) * btcToFiat),
      );

  /// Same conversion with exact inputs and results on all targets.
  BigInt satsToFiatMinorExact(BigInt sats, {required int fiatDecimals}) =>
      _halfEven(
        Rational(Int64Wire.check(sats)) *
            btcToFiat *
            _minorScale(fiatDecimals) /
            _satsPerBtc,
      );
}

Rational _minorScale(int decimals) {
  if (decimals < 0 || decimals > 4) throw RangeError.range(decimals, 0, 4);
  return Rational(BigInt.from(10).pow(decimals));
}

BigInt _halfEven(Rational value) {
  final numerator = value.numerator.abs();
  final denominator = value.denominator;
  var quotient = numerator ~/ denominator;
  final comparison = ((numerator % denominator) << 1).compareTo(denominator);
  if (comparison > 0 || (comparison == 0 && quotient.isOdd)) {
    quotient += BigInt.one;
  }
  return Int64Wire.check(value.numerator.isNegative ? -quotient : quotient);
}
