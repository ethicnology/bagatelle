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
    this.maxFinalizedSpotAge = const Duration(minutes: 30),
    DateTime Function()? now,
  }) : _cache = cache ?? InMemoryPriceCache(),
       _now = now ?? DateTime.now {
    if (spotTtl <= Duration.zero) {
      throw ArgumentError('Expected positive spot TTL');
    }
    if (maxFinalizedSpotAge <= Duration.zero) {
      throw ArgumentError('Expected positive maximum finalized spot age');
    }
  }

  final BullBitcoinPriceClient _bull;
  final ForexCascadeClient _forex;
  final PriceCache _cache;
  final DateTime Function() _now;
  final Duration spotTtl;
  final Duration maxFinalizedSpotAge;
  final _inFlight = <String, Future<RateSnapshot?>>{};
  final _providerTails = <String, Future<void>>{};
  final _provisional = <String, RateSnapshot>{};
  static const _bullProvider = 'provider:bullbitcoin';
  static const _forexProvider = 'provider:forex';

  Future<RateSnapshot?> resolveSpot(Currency fiat) {
    requireFiat(fiat);
    final scope = 'spot:${fiat.code}';
    return _coalesce(scope, () async {
      final cached = _cache.readSpot(fiat);
      final now = _now().toUtc();
      if (cached != null &&
          cached.expiresAtUtc.isAfter(now) &&
          _usableSpot(cached.snapshot) &&
          now.difference(cached.snapshot.observedAtUtc) <=
              maxFinalizedSpotAge) {
        return cached.snapshot;
      }
      final rate = await _resolve(scope, fiat, stale: cached?.snapshot);
      if (rate?.finality == RateFinality.finalized) {
        final ttlExpiry = _now().toUtc().add(spotTtl);
        final ageExpiry = rate!.observedAtUtc.add(maxFinalizedSpotAge);
        _cache.writeSpot(fiat, (
          snapshot: rate,
          expiresAtUtc: ttlExpiry.isBefore(ageExpiry) ? ttlExpiry : ageExpiry,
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
      if (cached != null && _usableQuote(cached, spot: false)) return cached;
      final rate = await _resolve(
        scope,
        fiat,
        utcMinute: utcMinute,
        stale: _cache.readSpot(fiat)?.snapshot,
      );
      if (rate?.finality != RateFinality.finalized || cached != null) {
        // A legacy oversized cache row is immutable but not usable.
        return rate;
      }
      final winner = _cache.writeHistorical(fiat, utcMinute, rate!);
      return _usableQuote(winner, spot: false) ? winner : rate;
    });
  }

  Future<RateSnapshot?> _resolve(
    String scope,
    Currency fiat, {
    int? utcMinute,
    RateSnapshot? stale,
  }) async {
    Duration? blockedFor;
    final rate = await _lookup(
      fiat,
      utcMinute: utcMinute,
      onBlocked: (delay) {
        blockedFor = delay;
      },
    );
    if (rate != null && _usableQuote(rate, spot: utcMinute == null)) {
      final checked =
          utcMinute == null &&
              _now().toUtc().difference(rate.observedAtUtc) >
                  maxFinalizedSpotAge
          ? _asProvisional(rate)!
          : rate;
      _provisional.remove(scope);
      if (checked.finality == RateFinality.provisional) {
        if (_provisional.length == 128) {
          _provisional.remove(_provisional.keys.first);
        }
        _provisional[scope] = checked;
      }
      return checked;
    }
    final previous = _provisional[scope];
    if (blockedFor != null &&
        previous != null &&
        _usableQuote(previous, spot: utcMinute == null)) {
      return previous;
    }
    if (stale != null && _usableSpot(stale)) return _asProvisional(stale);
    if (blockedFor != null) {
      throw RateSourceException(
        'Rate source cooling down',
        retryAfter: blockedFor,
      );
    }
    return null;
  }

  bool _usableSpot(RateSnapshot rate) => _usableQuote(rate, spot: true);

  bool _usableQuote(RateSnapshot rate, {required bool spot}) =>
      rate.btcUsdLeg.rate.toString().length <= maxRateDecimalLength &&
      rate.forexLeg.rate.toString().length <= maxRateDecimalLength &&
      (!spot ||
          rate.observedAtUtc.difference(_now().toUtc()) <= maxSpotFutureSkew);

  Future<RateSnapshot?> _lookup(
    Currency fiat, {
    int? utcMinute,
    required void Function(Duration) onBlocked,
  }) async {
    final btc = await _withProvider<RateLeg>(
      _bullProvider,
      (_) async {
        final rate = utcMinute == null
            ? await _bull.getRate()
            : await _bull.getIndexRateHistory(utcMinute: utcMinute);
        if (utcMinute == null &&
            rate != null &&
            rate.observedAtUtc.difference(_now().toUtc()) > maxSpotFutureSkew) {
          throw const RateSourceException(
            'Bull spot observation is in the future',
          );
        }
        return rate;
      },
      onBlocked: onBlocked,
      // A successful historical query may legitimately not cover T0.
      emptyIsFailure: false,
    );
    if (btc != null) {
      if (fiat == Currency.usd) {
        return _snapshot(
          btc,
          identityLeg(btc.observedAtUtc),
          RateFinality.finalized,
        );
      }
      final quote = await _withProvider<ForexQuote>(
        _forexProvider,
        (onRetryAfter) => utcMinute == null
            ? _forex.getSpot(
                fiat,
                btcLeg: btc,
                onRetryAfter: onRetryAfter,
                includeStaticFallback: false,
              )
            : _forex.getHistorical(
                fiat,
                utcMinute: utcMinute,
                btcLeg: btc,
                onRetryAfter: onRetryAfter,
                includeStaticFallback: false,
              ),
        onBlocked: onBlocked,
      );
      if (quote != null) return _snapshot(btc, quote.leg, quote.finality);
    }
    final file = await _forex.staticFallback?.fetch(
      nowUtc: _now().toUtc(),
      utcMinute: utcMinute,
    );
    final fallbackBtc = btc ?? file?.btcUsdLeg;
    if (file != null && fallbackBtc != null) {
      final fallbackFx = fiat == Currency.usd
          ? identityLeg(fallbackBtc.observedAtUtc)
          : file.forexLeg(fiat);
      if (fallbackFx != null) {
        return _snapshot(fallbackBtc, fallbackFx, file.finality);
      }
    }
    if (utcMinute == null || btc != null) return null;
    // Bull may return only recent candles. A spot quote is useful for
    // display but must not be stored as the canonical historical rate.
    return _asProvisional(await trySource(() => resolveSpot(fiat)));
  }

  // Queue the provider call, not a quote: different buckets must observe a
  // newly recorded cooldown before they send their own request.
  Future<T?> _withProvider<T>(
    String provider,
    Future<T?> Function(void Function(Duration)) request, {
    required void Function(Duration) onBlocked,
    bool emptyIsFailure = true,
  }) {
    final tail = _providerTails[provider] ?? Future<void>.value();
    final result = tail.then((_) async {
      final cooldown = _cache.readCooldown(provider);
      final remaining = cooldown?.retryAtUtc.difference(_now().toUtc());
      if (remaining != null && remaining > Duration.zero) {
        onBlocked(remaining);
        return null;
      }
      var completed = false;
      Duration? retryAfter;
      final rate = await trySource(() async {
        final value = await request((delay) {
          if (retryAfter == null || delay > retryAfter!) retryAfter = delay;
        });
        completed = true;
        return value;
      }, onRetryAfter: (delay) => retryAfter = delay);
      if (retryAfter != null ||
          !completed ||
          (emptyIsFailure && rate == null)) {
        final failures = ((cooldown?.failureCount ?? 0) + 1).clamp(1, 6);
        final localDelay = Duration(
          seconds: (30 << (failures - 1)).clamp(0, 900),
        );
        _cache.writeCooldown(provider, (
          failureCount: failures,
          retryAtUtc: _now().toUtc().add(retryAfter ?? localDelay),
        ));
      } else if (cooldown != null) {
        _cache.clearCooldown(provider);
      }
      return rate;
    });
    final next = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    _providerTails[provider] = next;
    return result.whenComplete(() {
      if (identical(_providerTails[provider], next)) {
        _providerTails.remove(provider);
      }
    });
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
