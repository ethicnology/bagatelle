import 'package:primitives/primitives.dart';

import 'bull_bitcoin_price_client.dart';
import 'forex_cascade_client.dart';
import 'price_cache.dart';
import 'rate_payload.dart';

/// Exact BTC/USD × USD/fiat snapshots with L1 in-flight and L2 quote caching.
final class PricerRepository {
  PricerRepository({
    required this._bull,
    required this._forex,
    PriceCache? cache,
    this.spotTtl = const Duration(minutes: 10),
    DateTime Function()? now,
  }) : _cache = cache ?? InMemoryPriceCache(),
       _now = now ?? DateTime.now {
    if (spotTtl <= Duration.zero) {
      throw ArgumentError('Expected positive spot TTL');
    }
  }

  final BullBitcoinPriceClient _bull;
  final ForexCascadeClient _forex;
  final PriceCache _cache;
  final DateTime Function() _now;
  final Duration spotTtl;
  final _inFlight = <String, Future<RateSnapshot?>>{};
  final _provisional = <String, RateSnapshot>{};

  Future<RateSnapshot?> resolveSpot(Currency fiat) {
    requireFiat(fiat);
    final scope = 'spot:${fiat.code}';
    return _coalesce(scope, () async {
      final cached = _cache.readSpot(fiat);
      if (cached != null && cached.expiresAtUtc.isAfter(_now().toUtc())) {
        return cached.snapshot;
      }
      final rate = await _resolve(scope, fiat, stale: cached?.snapshot);
      if (rate?.finality == RateFinality.finalized) {
        _cache.writeSpot(fiat, (
          snapshot: rate!,
          expiresAtUtc: _now().toUtc().add(spotTtl),
        ));
      }
      return rate;
    });
  }

  /// An offline or static estimate may be displayed, but must not be used to
  /// create an ExpenseRateFinalized operation unless it is finalized.
  Future<RateSnapshot?> resolveHistoricalAtT0(
    Currency fiat, {
    required int utcMinute,
  }) {
    requireFiat(fiat);
    if (utcAtMinute(utcMinute).isAfter(_now().toUtc())) {
      throw ArgumentError('T0 cannot be in the future');
    }
    final scope = 'history:${fiat.code}:$utcMinute';
    return _coalesce(scope, () async {
      final cached = _cache.readHistorical(fiat, utcMinute);
      if (cached != null) return cached;
      final rate = await _resolve(
        scope,
        fiat,
        utcMinute: utcMinute,
        stale: _cache.readSpot(fiat)?.snapshot,
      );
      return rate?.finality == RateFinality.finalized
          ? _cache.writeHistorical(fiat, utcMinute, rate!)
          : rate;
    });
  }

  Future<RateSnapshot?> _resolve(
    String scope,
    Currency fiat, {
    int? utcMinute,
    RateSnapshot? stale,
  }) async {
    final cooldown = _cache.readCooldown(scope);
    if (cooldown != null && _now().toUtc().isBefore(cooldown.retryAtUtc)) {
      return _provisional[scope] ??
          _asProvisional(stale) ??
          (throw RateSourceException(
            'Rate sources cooling down',
            retryAfter: cooldown.retryAtUtc.difference(_now().toUtc()),
          ));
    }

    var retryAfter = Duration.zero;
    final rate = await _lookup(
      fiat,
      utcMinute: utcMinute,
      onRetryAfter: (delay) {
        if (delay > retryAfter) retryAfter = delay;
      },
    );
    _provisional.remove(scope);
    if (rate?.finality == RateFinality.finalized) {
      if (cooldown != null) _cache.clearCooldown(scope);
      return rate;
    }

    final failures = ((cooldown?.failureCount ?? 0) + 1).clamp(1, 6);
    final exponential = Duration(seconds: 30 << (failures - 1));
    const ceiling = Duration(minutes: 15);
    final delay = retryAfter > exponential ? retryAfter : exponential;
    _cache.writeCooldown(scope, (
      failureCount: failures,
      retryAtUtc: _now().toUtc().add(delay > ceiling ? ceiling : delay),
    ));
    if (rate != null) {
      if (_provisional.length == 128) {
        _provisional.remove(_provisional.keys.first);
      }
      _provisional[scope] = rate;
    }
    return rate ?? _asProvisional(stale);
  }

  Future<RateSnapshot?> _lookup(
    Currency fiat, {
    int? utcMinute,
    required void Function(Duration) onRetryAfter,
  }) async {
    final btc = await trySource(
      utcMinute == null
          ? _bull.getRate
          : () => _bull.getIndexRateHistory(utcMinute: utcMinute),
      onRetryAfter: onRetryAfter,
    );
    if (btc != null) {
      final quote = await (utcMinute == null
          ? _forex.getSpot(fiat, btcLeg: btc, onRetryAfter: onRetryAfter)
          : _forex.getHistorical(
              fiat,
              utcMinute: utcMinute,
              btcLeg: btc,
              onRetryAfter: onRetryAfter,
            ));
      if (quote == null) return null;
      return _snapshot(btc, quote.leg, quote.finality);
    }
    final file = await _forex.staticFallback?.fetch(
      nowUtc: _now().toUtc(),
      utcMinute: utcMinute,
    );
    final fallbackBtc = file?.btcUsdLeg;
    if (file != null && fallbackBtc != null) {
      final fallbackFx = fiat == Currency.usd
          ? identityLeg(fallbackBtc.observedAtUtc)
          : file.forexLeg(fiat);
      if (fallbackFx != null) {
        return _snapshot(fallbackBtc, fallbackFx, file.finality);
      }
    }
    if (utcMinute == null) return null;
    // Bull may return only recent candles. A spot quote is useful for
    // display but must not be stored as the canonical historical rate.
    return _asProvisional(
      await trySource(() => resolveSpot(fiat), onRetryAfter: onRetryAfter),
    );
  }

  Future<RateSnapshot?> _coalesce(
    String key,
    Future<RateSnapshot?> Function() resolve,
  ) => _inFlight.putIfAbsent(
    key,
    () => Future<RateSnapshot?>.microtask(resolve).whenComplete(() {
      _inFlight.remove(key);
    }),
  );

  static RateSnapshot _snapshot(
    RateLeg btc,
    RateLeg forex,
    RateFinality finality,
  ) => RateSnapshot(
    btcUsdLeg: btc,
    forexLeg: forex,
    observedAtUtc: btc.observedAtUtc,
    finality: finality,
  );

  static RateSnapshot? _asProvisional(RateSnapshot? quote) => quote == null
      ? null
      : _snapshot(quote.btcUsdLeg, quote.forexLeg, RateFinality.provisional);
}
