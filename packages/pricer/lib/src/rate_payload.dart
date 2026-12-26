import 'dart:async';
import 'dart:convert';

import 'package:decimal/decimal.dart';
import 'package:http/http.dart' as http;
import 'package:primitives/primitives.dart';

final _jsonTokens = RegExp(
  r'"(?:[^"\\\x00-\x1f]|\\(?:["\\/bfnrt]|u[0-9a-fA-F]{4}))*"'
  r'|(-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?)',
);
final _decimal = RegExp(
  r'^-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE]([+-]?[0-9]+))?$',
);
final _integer = RegExp(r'^-?(?:0|[1-9][0-9]*)$');
final _date = RegExp(r'^\d{4}-\d{2}-\d{2}$');
final _instant = RegExp(
  r'^(\d{4}-\d{2}-\d{2})T(?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d'
  r'(?:\.\d{1,6})?(?:Z|[+-](?:[01]\d|2[0-3]):[0-5]\d)$',
);
const maxRateDecimalLength = 90;
const maxSpotFutureSkew = Duration(minutes: 5);
const _maxRetryAfter = Duration(hours: 24);
final _httpDate = RegExp(
  r'^(Mon|Tue|Wed|Thu|Fri|Sat|Sun), (\d{2}) '
  r'(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec) (\d{4}) '
  r'([01]\d|2[0-3]):([0-5]\d):([0-5]\d) GMT$',
);

Duration? _parseRetryAfter(String? value, DateTime now) {
  if (value == null) return null;
  final header = value.trim();
  if (RegExp(r'^[0-9]+$').hasMatch(header)) {
    final seconds = int.tryParse(header) ?? _maxRetryAfter.inSeconds;
    return Duration(seconds: seconds.clamp(0, _maxRetryAfter.inSeconds));
  }
  final match = _httpDate.firstMatch(header);
  if (match == null) return null;
  const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = 'JanFebMarAprMayJunJulAugSepOctNovDec';
  final month = months.indexOf(match[3]!) ~/ 3 + 1;
  final day = int.parse(match[2]!);
  final retryAt = DateTime.utc(
    int.parse(match[4]!),
    month,
    day,
    int.parse(match[5]!),
    int.parse(match[6]!),
    int.parse(match[7]!),
  );
  if (retryAt.month != month ||
      retryAt.day != day ||
      weekdays[retryAt.weekday - 1] != match[1]) {
    return null;
  }
  final delay = retryAt.difference(now);
  if (delay.isNegative) return Duration.zero;
  return delay > _maxRetryAfter ? _maxRetryAfter : delay;
}

/// Replaces numeric tokens (not contents of JSON strings) before decoding.
/// The JSON decoder still validates object, array, string and literal syntax.
Object? decodeRates(http.Response response, {required DateTime now}) {
  if (response.statusCode < 200 || response.statusCode >= 300) {
    throw RateSourceException(
      'HTTP ${response.statusCode}',
      retryAfter: _parseRetryAfter(response.headers['retry-after'], now),
    );
  }
  if (response.bodyBytes.length > 1024 * 1024) {
    throw const FormatException('Rate payload exceeds size limit');
  }
  final source = utf8.decode(response.bodyBytes);
  final lexical = source.replaceAllMapped(_jsonTokens, (match) {
    final number = match[1];
    if (number == null) return match[0]!;
    var next = match.end;
    while (next < source.length &&
        const [9, 10, 13, 32].contains(source.codeUnitAt(next))) {
      next++;
    }
    if (next < source.length && source.codeUnitAt(next) == 58) {
      throw const FormatException('Unquoted JSON object key');
    }
    return '"$number"';
  });
  return jsonDecode(lexical);
}

/// A remote provider was unavailable or rejected the rate request.
final class RateSourceException implements Exception {
  const RateSourceException(this.message, {this.retryAfter});
  final String message;
  final Duration? retryAfter;

  @override
  String toString() => 'RateSourceException: $message';
}

Future<T?> trySource<T>(
  Future<T?> Function() request, {
  void Function(Duration)? onRetryAfter,
}) async {
  try {
    return await request();
  } on RateSourceException catch (error) {
    if (error.retryAfter case final Duration delay) onRetryAfter?.call(delay);
    return null;
  } on FormatException {
    return null;
  } on http.ClientException {
    return null;
  } on TimeoutException {
    return null;
  }
}

Map<String, Object?> object(Object? value) {
  if (value is Map<String, Object?>) return value;
  throw const FormatException('Expected a rate object');
}

Decimal positiveDecimal(Object? value) {
  if (value is! String || value.length > maxRateDecimalLength) {
    throw const FormatException('Expected a bounded decimal token');
  }
  final match = _decimal.firstMatch(value);
  if (match == null || match.end != value.length) {
    throw const FormatException('Invalid decimal token');
  }
  final exponent = int.tryParse(match[1] ?? '0');
  if (exponent == null || exponent.abs() > 128) {
    throw const FormatException('Decimal exponent out of range');
  }
  final result = Decimal.parse(value);
  if (result <= Decimal.zero) throw const FormatException('Nonpositive rate');
  return boundedRateDecimal(result);
}

Decimal boundedRateDecimal(Decimal rate) {
  if (rate.toString().length > maxRateDecimalLength) {
    throw const FormatException('Rate exceeds canonical decimal length limit');
  }
  return rate;
}

BigInt wireInteger(Object? value) {
  if (value is! String ||
      value.length > 128 ||
      _integer.firstMatch(value)?.end != value.length) {
    throw const FormatException('Expected an exact integer rate field');
  }
  return BigInt.parse(value);
}

DateTime wireDate(Object? value) {
  if (value is! String || _date.firstMatch(value)?.end != value.length) {
    throw const FormatException('Expected a UTC calendar date');
  }
  final parsed = DateTime.parse('${value}T00:00:00Z');
  if (dayLabel(parsed) != value) {
    throw const FormatException('Invalid UTC calendar date');
  }
  return parsed;
}

DateTime wireInstant(Object? value) {
  if (value is! String) throw const FormatException('Expected a UTC instant');
  final match = _instant.firstMatch(value);
  if (match == null || match.end != value.length) {
    throw const FormatException('Expected an ISO 8601 instant with offset');
  }
  wireDate(match[1]);
  return DateTime.parse(value).toUtc();
}

String dayLabel(DateTime utc) => utc.toIso8601String().split('T').first;

int utcMinuteOf(DateTime instant) {
  final ms = instant.millisecondsSinceEpoch;
  return (ms - ms % Duration.millisecondsPerMinute) ~/
      Duration.millisecondsPerMinute;
}

DateTime utcAtMinute(int minute) {
  if (minute < -144000000000 || minute > 144000000000) {
    throw RangeError('UTC minute outside DateTime range');
  }
  return DateTime.fromMillisecondsSinceEpoch(
    minute * Duration.millisecondsPerMinute,
    isUtc: true,
  );
}

RateLeg identityLeg(DateTime btcObservedAtUtc) => RateLeg(
  pair: 'USD/USD',
  rate: Decimal.one,
  source: 'identity',
  observedAtUtc: btcObservedAtUtc,
);

void requireFiat(Currency fiat) {
  if (fiat == Currency.sats) throw ArgumentError('Expected a fiat currency');
}
