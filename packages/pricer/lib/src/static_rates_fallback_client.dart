import 'package:http/http.dart' as http;
import 'package:primitives/primitives.dart';

import 'rate_payload.dart';

/// Reads a same-origin feed when a provider is unreachable (e.g. Web CORS).
///
/// Spot: `{"observedAtUtc":"<ISO instant>","btcUsd":"<decimal>","rates":{...}}`.
/// History quotes may carry `bucketAtUtc`, the UTC hour for which an
/// observation was selected. Older feeds used the hour as `observedAtUtc`.
/// Both `btcUsd` and `rates` are optional; a feed may supply only one leg.
/// Values older than [maxAge] relative to the lookup instant are ignored.
/// Every static quote is provisional even when fresh.
final class StaticRatesFallbackClient {
  StaticRatesFallbackClient(
    this._client, {
    Uri? spotUri,
    Uri? historyUri,
    this.maxAge = const Duration(hours: 2),
    this.timeout = const Duration(seconds: 5),
  }) : spotUri = spotUri ?? Uri.parse('rates.json'),
       historyUri = historyUri ?? Uri.parse('rates-history.json') {
    if (maxAge <= Duration.zero) {
      throw ArgumentError('Expected positive maxAge');
    }
  }

  final http.Client _client;
  final Uri spotUri;
  final Uri historyUri;
  final Duration maxAge;
  final Duration timeout;

  Future<StaticRateQuote?> fetch({
    required DateTime nowUtc,
    int? utcMinute,
  }) => trySource(() async {
    final reference = utcMinute == null
        ? nowUtc.toUtc()
        : utcAtMinute(utcMinute);
    final uri = utcMinute == null ? spotUri : historyUri;
    final data = object(
      decodeRates(await _client.get(uri).timeout(timeout), now: nowUtc),
    );
    if (utcMinute == null) {
      return _fresh(StaticRateQuote(data), reference);
    }
    final entries = data['hourly'];
    if (entries is! List<Object?>) {
      throw const FormatException('Expected an array of hourly static quotes');
    }
    StaticRateQuote? best;
    for (final entry in entries) {
      final quote = StaticRateQuote(object(entry));
      final bucket = quote.bucketAtUtc;
      if (bucket.minute != 0 ||
          bucket.second != 0 ||
          bucket.millisecond != 0 ||
          bucket.microsecond != 0 ||
          bucket.isAfter(reference) ||
          quote.observedAtUtc.isAfter(bucket) ||
          bucket.difference(quote.observedAtUtc) > const Duration(hours: 1) ||
          _fresh(quote, reference) == null) {
        continue;
      }
      if (best == null || quote.observedAtUtc.isAfter(best.observedAtUtc)) {
        best = quote;
      }
    }
    return best;
  });

  StaticRateQuote? _fresh(StaticRateQuote quote, DateTime reference) {
    final age = reference.difference(quote.observedAtUtc);
    return age.isNegative || age > maxAge ? null : quote;
  }
}

final class StaticRateQuote {
  StaticRateQuote(this._data)
    : observedAtUtc = wireInstant(_data['observedAtUtc']);

  final Map<String, Object?> _data;
  final DateTime observedAtUtc;
  DateTime get bucketAtUtc => switch (_data['bucketAtUtc']) {
    null => observedAtUtc,
    final timestamp => wireInstant(timestamp),
  };
  RateFinality get finality => RateFinality.provisional;

  RateLeg? get btcUsdLeg => _leg('BTC/USD', _data['btcUsd']);

  RateLeg? forexLeg(Currency fiat) {
    final rates = _data['rates'];
    return rates is Map<String, Object?>
        ? _leg('USD/${fiat.code}', rates[fiat.code])
        : null;
  }

  RateLeg? _leg(String pair, Object? value) {
    try {
      return RateLeg(
        pair: pair,
        rate: positiveDecimal(value),
        source: 'static',
        observedAtUtc: utcAtMinute(utcMinuteOf(observedAtUtc)),
      );
    } on FormatException {
      return null;
    }
  }
}
