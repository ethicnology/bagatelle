import 'dart:convert';

import 'package:decimal/decimal.dart';
import 'package:http/http.dart' as http;
import 'package:primitives/primitives.dart';

import 'rate_payload.dart';

/// Public BTC/USD index client. The caller owns the injected HTTP client.
final class BullBitcoinPriceClient {
  BullBitcoinPriceClient(
    this._client, {
    Uri? endpoint,
    this.timeout = const Duration(seconds: 8),
    this.wrapParameters = true,
    DateTime Function()? now,
  }) : endpoint = endpoint ?? Uri.https('api.bullbitcoin.com', '/public/price'),
       _now = now ?? DateTime.now;

  final http.Client _client;
  final Uri endpoint;
  final Duration timeout;

  /// Mainnet requires `params.element`; set false for a flat-params proxy.
  final bool wrapParameters;
  final DateTime Function() _now;

  Future<RateLeg> getRate() async {
    final quote = object(await _rpc('getRate'));
    _checkPair(quote);
    final createdAt = quote['createdAt'];
    if (createdAt == null) {
      throw const RateSourceException('Missing createdAt on spot quote');
    }
    final now = _now().toUtc();
    final observed = wireInstant(createdAt);
    if (observed.difference(now) > maxSpotFutureSkew) {
      throw const RateSourceException('Bull spot observation is in the future');
    }
    return _leg(_price(quote), observed);
  }

  static const Duration _fifteenMinuteMaxAge = Duration(minutes: 90);
  static const Duration _fifteenMinuteLookback = Duration(hours: 1);
  static const Duration _dayLookback = Duration(hours: 72);
  static const Duration _dayLookahead = Duration(hours: 24);

  /// Selects the nearest canonical point at or before T0, never after it.
  ///
  /// Bull labels its fifteen-minute points with a period start and records
  /// when the rate became observable. In particular a rate recorded seconds
  /// after a bucket opened cannot finalize an expense at that bucket's start.
  ///
  /// Bull's `fifteen` interval only serves roughly the last 75 minutes, so
  /// older timestamps (or a `fifteen` miss) fall back to `interval: 'day'`.
  Future<RateLeg?> getIndexRateHistory({required int utcMinute}) async {
    final target = utcAtMinute(utcMinute);
    final nowUtc = _now().toUtc();

    if (nowUtc.difference(target) <= _fifteenMinuteMaxAge) {
      final recent = await _fetchHistoryWindow(
        target: target,
        from: target.subtract(_fifteenMinuteLookback),
        to: target.add(const Duration(minutes: 1)),
        interval: 'fifteen',
        source: 'bull-bitcoin-index',
      );
      if (recent != null) return recent;
    }

    final dayFrom = target.subtract(_dayLookback);
    final rawDayTo = target.add(_dayLookahead);
    final clampedDayTo = rawDayTo.isAfter(nowUtc) ? nowUtc : rawDayTo;
    final dayTo = clampedDayTo.isBefore(dayFrom) ? dayFrom : clampedDayTo;
    return _fetchHistoryWindow(
      target: target,
      from: dayFrom,
      to: dayTo,
      interval: 'day',
      source: 'bullbitcoin:day',
    );
  }

  Future<RateLeg?> _fetchHistoryWindow({
    required DateTime target,
    required DateTime from,
    required DateTime to,
    required String interval,
    required String source,
  }) async {
    final response = object(
      await _rpc('getIndexRateHistory', {
        'fromDate': '${from.millisecondsSinceEpoch}',
        'toDate': '${to.millisecondsSinceEpoch}',
        'interval': interval,
      }),
    );
    _checkPair(response);
    final quotes = response['rates'];
    if (quotes is! List<Object?>) {
      throw const FormatException('Expected an array of Bull rates');
    }
    ({DateTime period, DateTime published, Decimal rate})? best;
    var conflicting = false;
    for (final entry in quotes) {
      try {
        final point = object(entry);
        final period = wireInstant(point['periodStart'] ?? point['createdAt']);
        final published = wireInstant(
          point['createdAt'] ?? point['periodStart'],
        );
        if (period.isAfter(target) ||
            published.isAfter(target) ||
            period.isBefore(from)) {
          continue;
        }
        final rate = _price(point, inheritedPrecision: response['precision']);
        if (best == null ||
            period.isAfter(best.period) ||
            (period == best.period && published.isAfter(best.published))) {
          best = (period: period, published: published, rate: rate);
          conflicting = false;
        } else if (period == best.period &&
            published == best.published &&
            rate != best.rate) {
          conflicting = true;
        }
      } on FormatException {
        continue;
      }
    }
    if (conflicting) throw const FormatException('Conflicting Bull rates');
    if (best == null) return null;
    return _leg(
      best.rate,
      utcAtMinute(utcMinuteOf(best.period)),
      source: source,
    );
  }

  Future<Object?> _rpc(
    String method, [
    Map<String, String> extra = const {},
  ]) async {
    final params = {'fromCurrency': 'BTC', 'toCurrency': 'USD', ...extra};
    final response = await _client
        .post(
          endpoint,
          headers: const {'content-type': 'application/json'},
          body: jsonEncode({
            'jsonrpc': '2.0',
            'id': method,
            'method': method,
            'params': wrapParameters ? {'element': params} : params,
          }),
        )
        .timeout(timeout);
    final envelope = object(decodeRates(response, now: _now().toUtc()));
    if (envelope['jsonrpc'] != '2.0' ||
        envelope['id'] != method ||
        envelope.containsKey('error')) {
      throw const RateSourceException('Invalid Bull JSON-RPC response');
    }
    final result = object(envelope['result']);
    return result['element'] ?? result;
  }

  static void _checkPair(Map<String, Object?> data) {
    if ((data['fromCurrency'] ?? 'BTC') != 'BTC' ||
        (data['toCurrency'] ?? 'USD') != 'USD' ||
        (data['priceCurrency'] ?? 'USD') != 'USD') {
      throw const FormatException('Unexpected Bull currency pair');
    }
  }

  static Decimal _price(
    Map<String, Object?> data, {
    Object? inheritedPrecision,
  }) {
    // When both are present `price` is the customer quote, not the index.
    final token = data['indexPrice'] ?? data['rawIndexPrice'] ?? data['price'];
    if (token is! String || token.length > maxRateDecimalLength) {
      throw const FormatException('Expected a bounded Bull price');
    }
    final raw = wireInteger(token);
    final precision = wireInteger(data['precision'] ?? inheritedPrecision);
    if (raw <= BigInt.zero ||
        precision.isNegative ||
        precision > BigInt.from(128)) {
      throw const FormatException('Invalid Bull price or precision');
    }
    return boundedRateDecimal(
      Decimal.fromBigInt(raw).shift(-precision.toInt()),
    );
  }

  static RateLeg _leg(
    Decimal rate,
    DateTime observedAtUtc, {
    String source = 'bull-bitcoin-index',
  }) => RateLeg(
    pair: 'BTC/USD',
    rate: rate,
    source: source,
    observedAtUtc: observedAtUtc,
  );
}
