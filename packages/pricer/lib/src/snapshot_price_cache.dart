import 'dart:convert';

import 'package:decimal/decimal.dart';
import 'package:primitives/primitives.dart';

import 'price_cache.dart';

/// Session cache with an optional, serialized snapshot sink. Persistence is
/// best effort: a cache write failure cannot invalidate an authoritative quote.
final class SnapshotPriceCache implements PriceCache {
  SnapshotPriceCache({String? initial, required this._persist}) {
    if (initial == null) return;
    final (spot, history, cooldowns) = switch (jsonDecode(initial)) {
      [1, final List<Object?> spot, final List<Object?> history] => (
        spot,
        history,
        const <Object?>[],
      ),
      [
        2,
        final List<Object?> spot,
        final List<Object?> history,
        final List<Object?> cooldowns,
      ] =>
        (spot, history, cooldowns),
      _ => throw const FormatException('Unsupported price cache snapshot'),
    };
    for (final row in spot) {
      if (row case [
        final String code,
        final int expiry,
        final List<Object?> rate,
      ]) {
        final currency = Currency.fromCode(code);
        _cache.writeSpot(currency, (
          snapshot: _decodeRate(rate),
          expiresAtUtc: DateTime.fromMillisecondsSinceEpoch(
            expiry,
            isUtc: true,
          ),
        ));
        _spot[currency] = _cache.readSpot(currency)!;
      } else {
        throw const FormatException('Invalid spot cache entry');
      }
    }
    for (final row in history) {
      if (row case [
        final String code,
        final int minute,
        final List<Object?> rate,
      ]) {
        final currency = Currency.fromCode(code);
        _history[(currency, minute)] = _cache.writeHistorical(
          currency,
          minute,
          _decodeRate(rate),
        );
      } else {
        throw const FormatException('Invalid historical cache entry');
      }
    }
    for (final row in cooldowns) {
      if (row case [final String scope, final int count, final int retry]
          when count > 0) {
        _cooldowns[scope] = (
          failureCount: count,
          retryAtUtc: DateTime.fromMillisecondsSinceEpoch(retry, isUtc: true),
        );
      } else {
        throw const FormatException('Invalid source cooldown entry');
      }
    }
  }

  final Future<void> Function(String) _persist;
  final _cache = InMemoryPriceCache();
  final _spot = <Currency, CachedSpotQuote>{};
  final _history = <(Currency, int), RateSnapshot>{};
  final _cooldowns = <String, SourceCooldown>{};
  Future<void> _pending = Future.value();
  bool _closed = false;

  @override
  SourceCooldown? readCooldown(String scope) => _cooldowns[scope];

  @override
  void writeCooldown(String scope, SourceCooldown cooldown) {
    _cooldowns[scope] = cooldown;
    _save();
  }

  @override
  void clearCooldown(String scope) {
    if (_cooldowns.remove(scope) != null) _save();
  }

  @override
  CachedSpotQuote? readSpot(Currency fiat) => _cache.readSpot(fiat);

  @override
  RateSnapshot? readHistorical(Currency fiat, int utcMinute) =>
      _cache.readHistorical(fiat, utcMinute);

  @override
  void writeSpot(Currency fiat, CachedSpotQuote quote) {
    _cache.writeSpot(fiat, quote);
    _spot[fiat] = _cache.readSpot(fiat)!;
    _save();
  }

  @override
  RateSnapshot writeHistorical(
    Currency fiat,
    int utcMinute,
    RateSnapshot rate,
  ) {
    final winner = _cache.writeHistorical(fiat, utcMinute, rate);
    _history[(fiat, utcMinute)] = winner;
    _save();
    return winner;
  }

  void _save() {
    if (_closed) return;
    final snapshot = jsonEncode([
      2,
      [
        for (final item in _spot.entries)
          [
            item.key.code,
            item.value.expiresAtUtc.millisecondsSinceEpoch,
            _encodeRate(item.value.snapshot),
          ],
      ],
      [
        for (final item in _history.entries)
          [item.key.$1.code, item.key.$2, _encodeRate(item.value)],
      ],
      [
        for (final item in _cooldowns.entries)
          [
            item.key,
            item.value.failureCount,
            item.value.retryAtUtc.millisecondsSinceEpoch,
          ],
      ],
    ]);
    _pending = _pending
        .then((_) => _persist(snapshot))
        .then<void>((_) {}, onError: (Object _, StackTrace _) {});
  }

  Future<void> close() {
    _closed = true;
    return _pending;
  }
}

List<Object> _encodeRate(RateSnapshot snapshot) {
  List<String> leg(RateLeg leg) => [
    leg.pair,
    leg.rate.toString(),
    leg.source,
    leg.observedAtUtc.toIso8601String(),
  ];
  return [
    leg(snapshot.btcUsdLeg),
    leg(snapshot.forexLeg),
    snapshot.observedAtUtc.toIso8601String(),
  ];
}

RateSnapshot _decodeRate(List<Object?> values) {
  RateLeg leg(Object? record) => switch (record) {
    [
      final String pair,
      final String raw,
      final String source,
      final String observed,
    ] =>
      RateLeg(
        pair: pair,
        rate: Decimal.parse(raw),
        source: source,
        observedAtUtc: DateTime.parse(observed).toUtc(),
      ),
    _ => throw const FormatException('Invalid rate leg'),
  };
  return switch (values) {
    [final Object? btc, final Object? fiat, final String observed] =>
      RateSnapshot(
        btcUsdLeg: leg(btc),
        forexLeg: leg(fiat),
        observedAtUtc: DateTime.parse(observed).toUtc(),
        finality: RateFinality.finalized,
      ),
    _ => throw const FormatException('Invalid cached rate'),
  };
}
