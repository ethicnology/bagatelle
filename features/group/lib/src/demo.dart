import 'package:decimal/decimal.dart';
import 'package:primitives/primitives.dart';

RateSnapshot demoRate(Currency currency, DateTime time, {required bool spot}) =>
    RateSnapshot(
      btcUsdLeg: RateLeg(
        pair: 'BTC/USD',
        rate: Decimal.fromInt(spot ? 97850 : 70250),
        source: 'demo',
        observedAtUtc: time,
      ),
      forexLeg: RateLeg(
        pair: 'USD/${currency.code}',
        rate: Decimal.parse(currency == Currency.eur ? '0.93' : '1'),
        source: 'demo',
        observedAtUtc: time,
      ),
      observedAtUtc: time,
      finality: RateFinality.finalized,
    );
