import 'dart:async';
import 'dart:convert';

import 'package:decimal/decimal.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pricer/pricer.dart';
import 'package:primitives/primitives.dart';
import 'package:test/test.dart';

final _sunday = DateTime.utc(2026, 12, 20, 12, 15);
int _minute(DateTime date) => date.millisecondsSinceEpoch ~/ 60000;
DateTime _now() => _sunday;

http.Response _rpc(http.Request request, String result) {
  final body = jsonDecode(request.body) as Map<String, Object?>;
  return http.Response(
    '{"jsonrpc":"2.0","id":${jsonEncode(body['id'])},"result":$result}',
    200,
  );
}

const _bullPayload =
    '{"element":{"price":90071992547409931234567,"precision":18,'
    '"createdAt":"2026-12-20T12:15:00Z"}}';
const _history = '''
  {"element":{"precision":2,"rates":[
    {"periodStart":"2026-12-20T12:15:00Z","createdAt":"2026-12-20T12:15:02Z","indexPrice":99999},
    {"periodStart":"2026-12-20T12:00:00Z","createdAt":"2026-12-20T12:00:03Z","indexPrice":900719925474099323},
    {"periodStart":"2026-12-20T11:45:00Z","indexPrice":10000},
    {"periodStart":"2026-12-20T12:30:00Z","indexPrice":10000},
    {"periodStart":"yesterday","indexPrice":20000}
  ]}}
''';

final _btc = RateLeg(
  pair: 'BTC/USD',
  rate: Decimal.fromInt(50000),
  source: 'fixture',
  observedAtUtc: _sunday,
);

void main() {
  group('Bull Bitcoin', () {
    test('rejects oversized raw or scaled prices and future observations', () async {
      var payload = '';
      final client = MockClient((request) async => _rpc(request, payload));
      addTearDown(client.close);
      final bull = BullBitcoinPriceClient(client, now: _now);
      payload =
          '{"price":"${'1' * 91}","precision":20,"createdAt":"2026-12-20T12:15:00Z"}';
      await expectLater(bull.getRate(), throwsFormatException);
      payload =
          '{"price":"1","precision":90,"createdAt":"2026-12-20T12:15:00Z"}';
      await expectLater(bull.getRate(), throwsFormatException);
      payload =
          '{"price":"5","precision":0,"createdAt":"2026-12-20T12:20:01Z"}';
      await expectLater(bull.getRate(), throwsA(isA<RateSourceException>()));
    });

    test(
      'spot sends JSON-RPC and preserves a wire integer past 2^53',
      () async {
        final client = MockClient((request) async {
          expect(request.method, 'POST');
          expect(
            request.url,
            Uri.parse('https://api.bullbitcoin.com/public/price'),
          );
          final body = jsonDecode(request.body) as Map<String, Object?>;
          expect(body['jsonrpc'], '2.0');
          expect(body['method'], 'getRate');
          expect(body['params'], {
            'element': {'fromCurrency': 'BTC', 'toCurrency': 'USD'},
          });
          return _rpc(request, _bullPayload);
        });
        final rate = await BullBitcoinPriceClient(client, now: _now).getRate();
        expect(rate.rate.toString(), '90071.992547409931234567');
        expect(rate.observedAtUtc, _sunday);
      },
    );

    test('flat params and flat result also work; use the index over a retail quote', () async {
      final client = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, Object?>;
        expect(body['params'], {'fromCurrency': 'BTC', 'toCurrency': 'USD'});
        return _rpc(
          request,
          '{"price":"4900000","indexPrice":5000000,"precision":"2",'
          '"createdAt":"2026-12-20T12:15:00Z"}',
        );
      });
      final rate = await BullBitcoinPriceClient(
        client,
        wrapParameters: false,
      ).getRate();
      expect(rate.rate.toString(), '50000');
    });

    test('history selects the latest already-published canonical UTC bucket', () async {
      final client = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, Object?>;
        expect(body['method'], 'getIndexRateHistory');
        expect(body['params'], {
          'element': {
            'fromCurrency': 'BTC',
            'toCurrency': 'USD',
            'fromDate':
                '${_sunday.subtract(const Duration(hours: 1)).millisecondsSinceEpoch}',
            'toDate':
                '${_sunday.add(const Duration(minutes: 1)).millisecondsSinceEpoch}',
            'interval': 'fifteen',
          },
        });
        return _rpc(request, _history);
      });
      final rate = await BullBitcoinPriceClient(
        client,
        now: _now,
      ).getIndexRateHistory(utcMinute: _minute(_sunday));
      expect(rate?.rate.toString(), '9007199254740993.23');
      expect(rate?.observedAtUtc, DateTime.utc(2026, 12, 20, 12));
    });

    test('backdated T0 (>90m) queries interval day directly with exact Decimal precision', () async {
      final target = _sunday.subtract(const Duration(days: 3));
      final intervals = <String>[];
      final client = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, Object?>;
        final element =
            (body['params'] as Map<String, Object?>)['element']
                as Map<String, Object?>;
        intervals.add(element['interval'] as String);
        expect(
          element['fromDate'],
          '${target.subtract(const Duration(hours: 72)).millisecondsSinceEpoch}',
        );
        expect(
          element['toDate'],
          '${target.add(const Duration(hours: 24)).millisecondsSinceEpoch}',
        );
        return _rpc(
          request,
          '{"element":{"precision":2,"rates":['
          '{"periodStart":"2026-12-16T00:00:00Z","indexPrice":8800000},'
          '{"periodStart":"2026-12-17T00:00:00Z","indexPrice":900719925474099345},'
          '{"periodStart":"2026-12-18T00:00:00Z","indexPrice":9900000}'
          ']}}',
        );
      });
      final rate = await BullBitcoinPriceClient(
        client,
        now: _now,
      ).getIndexRateHistory(utcMinute: _minute(target));
      expect(intervals, ['day']);
      expect(rate?.rate.toString(), '9007199254740993.45');
      expect(rate?.source, 'bullbitcoin:day');
      expect(rate?.observedAtUtc, DateTime.utc(2026, 12, 17));
    });

    test('recent T0 falls back from fifteen to day when fifteen has no candle <= T0', () async {
      final target = _sunday.subtract(const Duration(minutes: 60));
      final intervals = <String>[];
      final client = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, Object?>;
        final element =
            (body['params'] as Map<String, Object?>)['element']
                as Map<String, Object?>;
        final interval = element['interval'] as String;
        intervals.add(interval);
        if (interval == 'fifteen') {
          return _rpc(
            request,
            '{"element":{"precision":2,"rates":['
            '{"periodStart":"2026-12-20T12:00:00Z","indexPrice":9500000}'
            ']}}',
          );
        }
        // toDate must be clamped <= nowUtc (_sunday).
        expect(element['toDate'], '${_sunday.millisecondsSinceEpoch}');
        return _rpc(
          request,
          '{"element":{"precision":2,"rates":['
          '{"periodStart":"2026-12-20T00:00:00Z","indexPrice":9123456}'
          ']}}',
        );
      });
      final rate = await BullBitcoinPriceClient(
        client,
        now: _now,
      ).getIndexRateHistory(utcMinute: _minute(target));
      expect(intervals, ['fifteen', 'day']);
      expect(rate?.rate.toString(), '91234.56');
      expect(rate?.source, 'bullbitcoin:day');
      expect(rate?.observedAtUtc, DateTime.utc(2026, 12, 20));
    });

    test('rejects a JSON-RPC error or a noninteger scaled price', () async {
      final client = MockClient(
        (request) async => _rpc(
          request,
          '{"price":900.001,"precision":2,"createdAt":"2026-12-20T12:15:00Z"}',
        ),
      );
      await expectLater(
        BullBitcoinPriceClient(client, now: _now).getRate(),
        throwsFormatException,
      );
      final bad = MockClient(
        (_) async => http.Response(
          '{"jsonrpc":"2.0","id":"getRate","error":{"code":-32602}}',
          200,
        ),
      );
      await expectLater(BullBitcoinPriceClient(bad).getRate(), throwsException);
    });
  });

  group('Forex cascade', () {
    test('USD is a synthetic identity without a network request', () async {
      final client = MockClient((_) async => fail('Unexpected HTTP call'));
      final cascade = ForexCascadeClient(client);
      final quote = (await cascade.getSpot(Currency.usd, btcLeg: _btc))!;
      expect(quote.finality, RateFinality.finalized);
      expect(quote.leg.pair, 'USD/USD');
      expect(quote.leg.rate, Decimal.one);
      expect(quote.leg.observedAtUtc, _btc.observedAtUtc);
      expect(quote.leg.source, 'identity');
    });

    test(
      'preserves pathological FX decimals, exponent tokens and escaped strings',
      () async {
        final client = MockClient((request) async {
          expect(request.url.host, 'api.frankfurter.dev');
          expect(request.url.path, '/v1/latest');
          expect(request.url.queryParameters, {
            'base': 'USD',
            'symbols': 'EUR',
          });
          return http.Response(
            r'{"ignore":"\\\"EUR\":0.01","base":"USD","date":"2026-12-18",'
            r'"rates":{"EUR":9.2345678901234567890123456789E-1}}',
            200,
          );
        });
        final quote = await ForexCascadeClient(
          client,
          now: _now,
        ).getSpot(Currency.eur, btcLeg: _btc);
        expect(quote?.leg.rate.toString(), '0.92345678901234567890123456789');
        expect(quote?.finality, RateFinality.finalized);
      },
    );

    test(
      'canonicalizes a Sunday historical lookup to the returned Friday',
      () async {
        final client = MockClient((request) async {
          expect(request.url.path, '/v1/2026-12-20');
          return http.Response(
            '{"base":"USD","date":"2026-12-18","rates":{"CHF":0.799}}',
            200,
          );
        });
        final quote = await ForexCascadeClient(client, now: _now).getHistorical(
          Currency.chf,
          utcMinute: _minute(_sunday),
          btcLeg: _btc,
        );
        expect(quote?.leg.observedAtUtc, DateTime.utc(2026, 12, 18));
        expect(quote?.finality, RateFinality.finalized);
      },
    );

    test('does not use a same-day ECB close for historical T0', () async {
      final paths = <String>[];
      final monday = DateTime.utc(2026, 12, 21, 9);
      final client = MockClient((request) async {
        paths.add(request.url.path);
        final returned = paths.length == 1 ? '2026-12-21' : '2026-12-18';
        return http.Response(
          '{"base":"USD","date":"$returned","rates":{"EUR":1}}',
          200,
        );
      });
      final quote = await ForexCascadeClient(
        client,
        now: () => monday,
      ).getHistorical(Currency.eur, utcMinute: _minute(monday), btcLeg: _btc);
      expect(paths, ['/v1/2026-12-21', '/v1/2026-12-20']);
      expect(quote?.leg.observedAtUtc, DateTime.utc(2026, 12, 18));
    });

    test('falls from Frankfurter and jsDelivr to Cloudflare Pages', () async {
      final hosts = <String>[];
      final client = MockClient((request) async {
        hosts.add(request.url.host);
        if (request.url.host == 'latest.currency-api.pages.dev') {
          return http.Response(
            '{"date":"2026-12-20","usd":{"crc":493.000000000000021}}',
            200,
          );
        }
        return http.Response('unavailable', 503);
      });
      final result = await ForexCascadeClient(
        client,
        now: _now,
      ).getSpot(Currency.crc, btcLeg: _btc);
      expect(hosts, [
        'api.frankfurter.dev',
        'cdn.jsdelivr.net',
        'latest.currency-api.pages.dev',
      ]);
      expect(result?.leg.rate.toString(), '493.000000000000021');
    });

    test('Open ER is used only on spot; dated fallback stays provisional', () async {
      final uris = <Uri>[];
      final client = MockClient((request) async {
        uris.add(request.url);
        if (request.url.host == 'open.er-api.com') {
          final seconds = _sunday.millisecondsSinceEpoch ~/ 1000;
          return http.Response(
            '{"result":"success","base_code":"USD","time_last_update_unix":$seconds,"rates":{"CAD":1.34}}',
            200,
          );
        }
        if (request.url.path == 'rates-history.json') {
          return http.Response('''
            {"hourly":[
              {"bucketAtUtc":"2026-12-20T12:00:00Z","observedAtUtc":"2026-12-20T11:45:00Z","rates":{"CAD":1.35}},
              {"observedAtUtc":"2026-12-20T13:00:00Z","rates":{"CAD":2.0}}
            ]}
          ''', 200);
        }
        return http.Response('unavailable', 503);
      });
      final cascade = ForexCascadeClient(
        client,
        now: _now,
        staticFallback: StaticRatesFallbackClient(client),
      );
      final spot = await cascade.getSpot(Currency.cad, btcLeg: _btc);
      expect(spot?.leg.source, 'open.er-api.com');
      expect(spot?.finality, RateFinality.finalized);
      uris.clear();
      final history = await cascade.getHistorical(
        Currency.cad,
        utcMinute: _minute(_sunday),
        btcLeg: _btc,
      );
      expect(uris.map((uri) => uri.host), [
        'api.frankfurter.dev',
        'cdn.jsdelivr.net',
        '2026-12-19.currency-api.pages.dev',
        '',
      ]);
      expect(uris[1].path, contains('@2026-12-19/'));
      expect(history?.leg.rate.toString(), '1.35');
      expect(history?.leg.observedAtUtc, DateTime.utc(2026, 12, 20, 11, 45));
      expect(history?.finality, RateFinality.provisional);
    });

    test(
      'static max age bounds fallbacks, even when they would be provisional',
      () async {
        final client = MockClient(
          (request) async => request.url.path == 'rates.json'
              ? http.Response(
                  '{"observedAtUtc":"2026-12-20T12:00:00Z","rates":{"JPY":151.123456789}}',
                  200,
                )
              : http.Response('', 500),
        );
        final fallback = StaticRatesFallbackClient(
          client,
          maxAge: const Duration(minutes: 15),
        );
        final fresh = ForexCascadeClient(
          client,
          now: _now,
          staticFallback: fallback,
        );
        final old = ForexCascadeClient(
          client,
          now: () => _sunday.add(const Duration(seconds: 1)),
          staticFallback: fallback,
        );
        expect(
          (await fresh.getSpot(Currency.jpy, btcLeg: _btc))?.finality,
          RateFinality.provisional,
        );
        expect(await old.getSpot(Currency.jpy, btcLeg: _btc), isNull);
      },
    );
  });

  group('Pricer repository', () {
    for (final createdAt in ['', ',"createdAt":null']) {
      test(
        'spot without a source timestamp is unavailable ($createdAt)',
        () async {
          final client = MockClient(
            (request) async =>
                _rpc(request, '{"price":50000,"precision":0$createdAt}'),
          );
          addTearDown(client.close);
          final cache = InMemoryPriceCache();
          final repo = PricerRepository(
            bull: BullBitcoinPriceClient(client, now: _now),
            forex: ForexCascadeClient(client, now: _now),
            cache: cache,
            now: _now,
          );
          expect(await repo.resolveSpot(Currency.usd), isNull);
          expect(cache.readSpot(Currency.usd), isNull);
        },
      );
    }

    test('a replayed spot rate cannot be finalized or stored', () async {
      final client = MockClient(
        (request) async => _rpc(
          request,
          '{"price":50000,"precision":0,"createdAt":"2026-12-20T11:44:59Z"}',
        ),
      );
      addTearDown(client.close);
      final cache = InMemoryPriceCache();
      final repo = PricerRepository(
        bull: BullBitcoinPriceClient(client, now: _now),
        forex: ForexCascadeClient(client, now: _now),
        cache: cache,
        now: _now,
      );
      expect(
        (await repo.resolveSpot(Currency.usd))?.finality,
        RateFinality.provisional,
      );
      expect(cache.readSpot(Currency.usd), isNull);
    });

    test('a still-TTL-valid spot quote ages out of finality', () async {
      var now = _sunday;
      final client = MockClient(
        (request) async => _rpc(
          request,
          '{"price":50000,"precision":0,"createdAt":"2026-12-20T12:00:00Z"}',
        ),
      );
      addTearDown(client.close);
      final repo = PricerRepository(
        bull: BullBitcoinPriceClient(client, now: () => now),
        forex: ForexCascadeClient(client, now: () => now),
        now: () => now,
        spotTtl: const Duration(hours: 1),
      );
      expect(
        (await repo.resolveSpot(Currency.usd))?.finality,
        RateFinality.finalized,
      );
      now = now.add(const Duration(minutes: 16));
      expect(
        (await repo.resolveSpot(Currency.usd))?.finality,
        RateFinality.provisional,
      );
    });

    for (final forex in [false, true]) {
      test(
        'parallel historical buckets share ${forex ? 'Forex' : 'Bull'} backoff',
        () async {
          var bullRequests = 0;
          var fxRequests = 0;
          final cache = InMemoryPriceCache();
          final client = MockClient((request) async {
            if (request.method == 'POST') {
              bullRequests++;
              if (forex) return _rpc(request, _history);
            } else {
              fxRequests++;
            }
            return http.Response(
              '',
              429,
              headers: {
                'retry-after': forex ? '120' : 'Sun, 20 Dec 2026 12:50:00 GMT',
              },
            );
          });
          addTearDown(client.close);
          final repo = PricerRepository(
            bull: BullBitcoinPriceClient(client, now: _now),
            forex: ForexCascadeClient(client, now: _now),
            cache: cache,
            now: _now,
          );
          final target = _minute(_sunday);
          await Future.wait(
            List.generate(10, (i) async {
              try {
                await repo.resolveHistoricalAtT0(
                  Currency.eur,
                  utcMinute: target - i,
                );
              } on RateSourceException {
                // Followers without a useful fallback report the shared cooldown.
              }
            }),
          );
          expect(bullRequests, forex ? 10 : 1);
          expect(fxRequests, forex ? 3 : 0);
          expect(
            cache.readCooldown(
              forex ? 'provider:forex' : 'provider:bullbitcoin',
            ),
            (
              failureCount: 1,
              retryAtUtc: _sunday.add(Duration(minutes: forex ? 2 : 35)),
            ),
          );
        },
      );
    }

    test('only locally computed retry delays cap at fifteen minutes', () async {
      var now = _sunday;
      final client = MockClient((_) async => http.Response('', 503));
      addTearDown(client.close);
      final cache = InMemoryPriceCache();
      final repo = PricerRepository(
        bull: BullBitcoinPriceClient(client, now: () => now),
        forex: ForexCascadeClient(client, now: () => now),
        cache: cache,
        now: () => now,
      );
      for (final seconds in [30, 60, 120, 240, 480, 900, 900]) {
        expect(await repo.resolveSpot(Currency.usd), isNull);
        now = now.add(Duration(seconds: seconds));
        expect(cache.readCooldown('provider:bullbitcoin')?.retryAtUtc, now);
      }
    });

    test(
      'coalesces ten simultaneous identical requests into one HTTP trip',
      () async {
        final gate = Completer<void>();
        var requests = 0;
        final client = MockClient((request) async {
          requests++;
          await gate.future;
          return _rpc(request, _bullPayload);
        });
        final repo = PricerRepository(
          bull: BullBitcoinPriceClient(client, now: _now),
          forex: ForexCascadeClient(client, now: _now),
          now: _now,
        );
        final futures = List.generate(
          10,
          (_) => repo.resolveSpot(Currency.usd),
        );
        expect(
          futures.every((future) => identical(futures.first, future)),
          isTrue,
        );
        gate.complete();
        final quotes = await Future.wait(futures);
        expect(requests, 1);
        expect(quotes.every((quote) => identical(quote, quotes.first)), isTrue);
        expect(await repo.resolveSpot(Currency.usd), same(quotes.first));
        expect(requests, 1);
      },
    );

    test(
      'an older T0 outside the Bull window uses a provisional spot quote',
      () async {
        final client = MockClient((request) async {
          return _rpc(
            request,
            request.body.contains('getIndexRateHistory')
                ? _history
                : _bullPayload,
          );
        });
        addTearDown(client.close);
        final cache = InMemoryPriceCache();
        final repo = PricerRepository(
          bull: BullBitcoinPriceClient(client, now: _now),
          forex: ForexCascadeClient(client, now: _now),
          cache: cache,
          now: _now,
        );
        final minute = _minute(_sunday.subtract(const Duration(days: 1)));
        final quote = await repo.resolveHistoricalAtT0(
          Currency.usd,
          utcMinute: minute,
        );
        expect(quote?.finality, RateFinality.provisional);
        expect(
          quote?.btcUsdLeg.rate,
          (await repo.resolveSpot(Currency.usd))?.btcUsdLeg.rate,
        );
        expect(cache.readHistorical(Currency.usd, minute), isNull);
      },
    );

    test(
      'offline estimates are provisional, then backfilled and locked online',
      () async {
        var offline = false;
        var now = _sunday;
        final client = MockClient((request) async {
          if (offline) throw http.ClientException('offline');
          return _rpc(
            request,
            request.body.contains('getIndexRateHistory')
                ? _history
                : _bullPayload,
          );
        });
        final repo = PricerRepository(
          bull: BullBitcoinPriceClient(client, now: () => now),
          forex: ForexCascadeClient(client, now: () => now),
          now: () => now,
          spotTtl: const Duration(minutes: 1),
        );
        final spot = await repo.resolveSpot(Currency.usd);
        expect(spot?.finality, RateFinality.finalized);
        now = now.add(const Duration(minutes: 1));
        offline = true;
        expect(
          (await repo.resolveSpot(Currency.usd))?.finality,
          RateFinality.provisional,
        );
        final provisional = await repo.resolveHistoricalAtT0(
          Currency.usd,
          utcMinute: _minute(_sunday),
        );
        expect(provisional?.finality, RateFinality.provisional);
        expect(provisional?.btcUsdLeg.rate, spot?.btcUsdLeg.rate);
        await expectLater(
          repo.resolveHistoricalAtT0(Currency.eur, utcMinute: _minute(_sunday)),
          throwsA(isA<RateSourceException>()),
        );
        offline = false;
        now = now.add(const Duration(seconds: 30));
        final finalRate = await repo.resolveHistoricalAtT0(
          Currency.usd,
          utcMinute: _minute(_sunday),
        );
        expect(finalRate?.finality, RateFinality.finalized);
        expect(finalRate?.btcUsdLeg.rate.toString(), '9007199254740993.23');
        offline = true;
        expect(
          await repo.resolveHistoricalAtT0(
            Currency.usd,
            utcMinute: _minute(_sunday),
          ),
          same(finalRate),
        );
      },
    );

    test('Forex Retry-After survives a cache reopen and takes precedence over backoff', () async {
      var requests = 0;
      var now = _sunday;
      var retryHeader = '45';
      final client = MockClient((request) async {
        if (request.method == 'POST') return _rpc(request, _history);
        requests++;
        return http.Response('', 503, headers: {'retry-after': retryHeader});
      });
      addTearDown(client.close);
      String? snapshot;
      final cache = SnapshotPriceCache(
        initial: '[1,[],[]]',
        persist: (value) async => snapshot = value,
      );
      PricerRepository repo(PriceCache prices) => PricerRepository(
        bull: BullBitcoinPriceClient(client, now: () => now),
        forex: ForexCascadeClient(client, now: () => now),
        cache: prices,
        now: () => now,
      );
      final minute = _minute(_sunday);
      Future<RateSnapshot?> lookup(PricerRepository repo) =>
          repo.resolveHistoricalAtT0(Currency.eur, utcMinute: minute);
      expect(await lookup(repo(cache)), isNull);
      expect(requests, 3);
      await cache.close();
      final reopened = SnapshotPriceCache(
        initial: snapshot,
        persist: (_) async {},
      );
      addTearDown(reopened.close);
      final pricer = repo(reopened);
      now = now.add(const Duration(seconds: 44));
      await expectLater(
        lookup(pricer),
        throwsA(
          isA<RateSourceException>().having(
            (e) => e.retryAfter,
            'remaining delay',
            const Duration(seconds: 1),
          ),
        ),
      );
      expect(requests, 3);
      now = now.add(const Duration(seconds: 1));
      retryHeader = '1';
      expect(await lookup(pricer), isNull);
      expect(requests, 6);
      expect(reopened.readCooldown('provider:forex'), (
        failureCount: 2,
        retryAtUtc: now.add(const Duration(seconds: 1)),
      ));
    });

    test(
      'can use a complete static cross when Bull is blocked by CORS',
      () async {
        final client = MockClient((request) async {
          if (request.method == 'POST') throw http.ClientException('CORS');
          expect(request.url.path, 'rates.json');
          return http.Response(
            '{"observedAtUtc":"2026-12-20T12:00:00Z","btcUsd":50000.1,"rates":{"EUR":0.875}}',
            200,
          );
        });
        final cache = InMemoryPriceCache();
        final repo = PricerRepository(
          bull: BullBitcoinPriceClient(client, now: _now),
          forex: ForexCascadeClient(
            client,
            now: _now,
            staticFallback: StaticRatesFallbackClient(client),
          ),
          cache: cache,
          now: _now,
        );
        final quote = await repo.resolveSpot(Currency.eur);
        expect(quote?.btcToFiat.toDecimal().toString(), '43750.0875');
        expect(quote?.finality, RateFinality.provisional);
        expect(cache.readSpot(Currency.eur), isNull);
      },
    );
  });
}
