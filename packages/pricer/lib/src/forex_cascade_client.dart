import 'package:http/http.dart' as http;
import 'package:primitives/primitives.dart';

import 'rate_payload.dart';
import 'static_rates_fallback_client.dart';

typedef ForexQuote = ({RateLeg leg, RateFinality finality});

/// Keyless USD/fiat rates, from the strongest available provider downwards.
final class ForexCascadeClient {
  ForexCascadeClient(
    this._client, {
    this.staticFallback,
    this.timeout = const Duration(seconds: 5),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final http.Client _client;
  final StaticRatesFallbackClient? staticFallback;
  final Duration timeout;
  final DateTime Function() _now;

  Future<ForexQuote?> getSpot(
    Currency fiat, {
    required RateLeg btcLeg,
    void Function(Duration)? onRetryAfter,
    bool includeStaticFallback = true,
  }) => _lookup(
    fiat,
    btcLeg,
    onRetryAfter: onRetryAfter,
    includeStaticFallback: includeStaticFallback,
  );

  Future<ForexQuote?> getHistorical(
    Currency fiat, {
    required int utcMinute,
    required RateLeg btcLeg,
    void Function(Duration)? onRetryAfter,
    bool includeStaticFallback = true,
  }) => _lookup(
    fiat,
    btcLeg,
    utcMinute: utcMinute,
    onRetryAfter: onRetryAfter,
    includeStaticFallback: includeStaticFallback,
  );

  Future<ForexQuote?> _lookup(
    Currency fiat,
    RateLeg btcLeg, {
    int? utcMinute,
    void Function(Duration)? onRetryAfter,
    required bool includeStaticFallback,
  }) async {
    requireFiat(fiat);
    if (fiat == Currency.usd) {
      return (
        leg: identityLeg(btcLeg.observedAtUtc),
        finality: RateFinality.finalized,
      );
    }
    final now = _now().toUtc();
    final target = utcMinute == null ? null : utcAtMinute(utcMinute);
    final today = wireDate(dayLabel(target ?? now));
    final priorDay = today.subtract(const Duration(days: 1));
    Future<RateLeg?> attempt(Future<RateLeg?> Function() request) =>
        trySource(request, onRetryAfter: onRetryAfter);
    final leg =
        await attempt(() => _frankfurter(fiat, today, target != null)) ??
        await attempt(
          () => _fawaz(
            fiat,
            today,
            target == null ? null : priorDay,
            pages: false,
          ),
        ) ??
        await attempt(
          () => _fawaz(
            fiat,
            today,
            target == null ? null : priorDay,
            pages: true,
          ),
        ) ??
        (target == null ? await attempt(() => _open(fiat, now)) : null);
    if (leg != null) return (leg: leg, finality: RateFinality.finalized);
    if (!includeStaticFallback) return null;
    final file = await staticFallback?.fetch(nowUtc: now, utcMinute: utcMinute);
    if (file == null) return null;
    final fallback = file.forexLeg(fiat);
    if (fallback == null) return null;
    return (leg: fallback, finality: file.finality);
  }

  Future<RateLeg> _frankfurter(
    Currency fiat,
    DateTime day,
    bool historical,
  ) async {
    Future<Map<String, Object?>> fetch(String date) => _get(
      Uri.https('api.frankfurter.dev', '/v1/$date', {
        'base': 'USD',
        'symbols': fiat.code,
      }),
    );
    var data = await fetch(historical ? dayLabel(day) : 'latest');
    if (historical && wireDate(data['date']) == day) {
      // A same-day daily reference rate has no publication timestamp and may
      // include a close after T0. Use the prior business day's close instead.
      data = await fetch(dayLabel(day.subtract(const Duration(days: 1))));
    }
    if (data['base'] != 'USD') {
      throw const FormatException('Unexpected FX base');
    }
    final observed = wireDate(data['date']);
    _validateDaily(observed, day, historical: historical);
    return _leg(
      fiat,
      object(data['rates'])[fiat.code],
      'frankfurter',
      observed,
    );
  }

  Future<RateLeg> _fawaz(
    Currency fiat,
    DateTime day,
    DateTime? historicalDate, {
    required bool pages,
  }) async {
    final date = historicalDate == null ? 'latest' : dayLabel(historicalDate);
    const path = '/v1/currencies/usd.json';
    final data = await _get(
      pages
          ? Uri.https('$date.currency-api.pages.dev', path)
          : Uri.https(
              'cdn.jsdelivr.net',
              '/npm/@fawazahmed0/currency-api@$date$path',
            ),
    );
    final observed = wireDate(data['date']);
    _validateDaily(observed, day, historical: historicalDate != null);
    return _leg(
      fiat,
      object(data['usd'])[fiat.code.toLowerCase()],
      'fawazahmed0',
      observed,
    );
  }

  Future<RateLeg> _open(Currency fiat, DateTime now) async {
    final data = await _get(Uri.https('open.er-api.com', '/v6/latest/USD'));
    if (data['result'] != 'success' || data['base_code'] != 'USD') {
      throw const FormatException('Unexpected open.er-api.com response');
    }
    final seconds = wireInteger(data['time_last_update_unix']);
    if (seconds.isNegative || seconds > BigInt.from(8640000000000)) {
      throw const FormatException('Invalid FX update timestamp');
    }
    final observed = DateTime.fromMillisecondsSinceEpoch(
      seconds.toInt() * 1000,
      isUtc: true,
    );
    if (observed.isAfter(now) ||
        now.difference(observed) > const Duration(days: 7)) {
      throw const FormatException('FX timestamp outside lookup window');
    }
    return _leg(
      fiat,
      object(data['rates'])[fiat.code],
      'open.er-api.com',
      utcAtMinute(utcMinuteOf(observed)),
    );
  }

  Future<Map<String, Object?>> _get(Uri uri) async => object(
    decodeRates(await _client.get(uri).timeout(timeout), now: _now().toUtc()),
  );

  static void _validateDaily(
    DateTime observed,
    DateTime day, {
    required bool historical,
  }) {
    if (observed.isAfter(day) ||
        (historical && observed == day) ||
        day.difference(observed) > const Duration(days: 7)) {
      throw const FormatException('FX date outside lookup window');
    }
  }

  static RateLeg _leg(
    Currency fiat,
    Object? value,
    String source,
    DateTime date,
  ) => RateLeg(
    pair: 'USD/${fiat.code}',
    rate: positiveDecimal(value),
    source: source,
    observedAtUtc: date,
  );
}
