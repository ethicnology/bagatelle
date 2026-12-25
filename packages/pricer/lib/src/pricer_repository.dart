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
    this.spotTtl = const Duration(minutes: 5),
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

  Future<RateSnapshot?> resolveSpot(Currency fiat) {
    requireFiat(fiat);
    return _coalesce('spot:${fiat.code}', () async {
      final cached = _cache.readSpot(fiat);
      if (cached != null && cached.expiresAtUtc.isAfter(_now().toUtc())) {
        return cached.snapshot;
      }
      final rate = await _lookup(fiat);
      if (rate == null) return _asProvisional(cached?.snapshot);
      if (rate.finality == RateFinality.finalized) {
        _cache.writeSpot(fiat, (
          snapshot: rate,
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
    return _coalesce('history:${fiat.code}:$utcMinute', () async {
      final cached = _cache.readHistorical(fiat, utcMinute);
      if (cached != null) return cached;
      final rate = await _lookup(fiat, utcMinute: utcMinute);
      if (rate == null) return _asProvisional(_cache.readSpot(fiat)?.snapshot);
      return rate.finality == RateFinality.finalized
          ? _cache.writeHistorical(fiat, utcMinute, rate)
          : rate;
    });
  }

  Future<RateSnapshot?> _lookup(Currency fiat, {int? utcMinute}) async {
    final btc = await trySource(
      utcMinute == null
          ? _bull.getRate
          : () => _bull.getIndexRateHistory(utcMinute: utcMinute),
    );
    if (btc != null) {
      final quote = await (utcMinute == null
          ? _forex.getSpot(fiat, btcLeg: btc)
          : _forex.getHistorical(fiat, utcMinute: utcMinute, btcLeg: btc));
      if (quote == null) return null;
      return _snapshot(btc, quote.leg, quote.finality);
    }
    final file = await _forex.staticFallback?.fetch(
      nowUtc: _now().toUtc(),
      utcMinute: utcMinute,
    );
    final fallbackBtc = file?.btcUsdLeg;
    if (file == null || fallbackBtc == null) return null;
    final fallbackFx = fiat == Currency.usd
        ? identityLeg(fallbackBtc.observedAtUtc)
        : file.forexLeg(fiat);
    if (fallbackFx == null) return null;
    return _snapshot(fallbackBtc, fallbackFx, file.finality);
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
