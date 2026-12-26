import 'package:primitives/primitives.dart';

typedef CachedSpotQuote = ({RateSnapshot snapshot, DateTime expiresAtUtc});
typedef SourceCooldown = ({int failureCount, DateTime retryAtUtc});

/// Storage boundary. Only finalized snapshots belong in either cache table.
abstract interface class PriceCache {
  CachedSpotQuote? readSpot(Currency fiat);
  void writeSpot(Currency fiat, CachedSpotQuote quote);

  RateSnapshot? readHistorical(Currency fiat, int utcMinute);

  /// Inserts once and returns the persisted winner, including on a replay.
  RateSnapshot writeHistorical(Currency fiat, int utcMinute, RateSnapshot rate);

  /// [scope] identifies the upstream provider, independently of any quote key.
  SourceCooldown? readCooldown(String scope);
  void writeCooldown(String scope, SourceCooldown cooldown);
  void clearCooldown(String scope);
}

abstract interface class NativePriceCache implements PriceCache {
  void close();
}

/// Session-scoped cache for browsers without a persistent adapter and for tests.
final class InMemoryPriceCache implements PriceCache {
  final _spot = <Currency, CachedSpotQuote>{};
  final _history = <(Currency, int), RateSnapshot>{};
  final _cooldowns = <String, SourceCooldown>{};

  @override
  SourceCooldown? readCooldown(String scope) => _cooldowns[scope];

  @override
  void writeCooldown(String scope, SourceCooldown cooldown) {
    _cooldowns[scope] = cooldown;
  }

  @override
  void clearCooldown(String scope) => _cooldowns.remove(scope);

  @override
  CachedSpotQuote? readSpot(Currency fiat) => _spot[fiat];

  @override
  void writeSpot(Currency fiat, CachedSpotQuote quote) {
    checkCacheSnapshot(fiat, quote.snapshot);
    final old = _spot[fiat];
    if (old == null ||
        !quote.snapshot.observedAtUtc.isBefore(old.snapshot.observedAtUtc)) {
      _spot[fiat] = quote;
    }
  }

  @override
  RateSnapshot? readHistorical(Currency fiat, int utcMinute) =>
      _history[(fiat, utcMinute)];

  @override
  RateSnapshot writeHistorical(
    Currency fiat,
    int utcMinute,
    RateSnapshot rate,
  ) {
    checkCacheSnapshot(fiat, rate);
    return _history.putIfAbsent((fiat, utcMinute), () => rate);
  }
}

void checkCacheSnapshot(Currency fiat, RateSnapshot rate) {
  if (rate.finality != RateFinality.finalized ||
      rate.forexLeg.pair != 'USD/${fiat.code}') {
    throw ArgumentError('Expected a finalized quote in the requested fiat');
  }
}
