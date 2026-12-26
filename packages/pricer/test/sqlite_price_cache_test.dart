@TestOn('vm')
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:decimal/decimal.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pricer/pricer.dart';
import 'package:primitives/primitives.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

final _observed = DateTime.utc(2026, 12, 21, 12, 15);
final _minute = _observed.millisecondsSinceEpoch ~/ 60000;

DatabaseKey32 _key(int byte) =>
    DatabaseKey32(Uint8List(32)..fillRange(0, 32, byte));

RateSnapshot _quote(String price) => RateSnapshot(
  btcUsdLeg: RateLeg(
    pair: 'BTC/USD',
    rate: Decimal.parse(price),
    source: 'bull-bitcoin-index',
    observedAtUtc: _observed,
  ),
  forexLeg: RateLeg(
    pair: 'USD/JPY',
    rate: Decimal.parse('151.12345678901234567890'),
    source: 'frankfurter',
    observedAtUtc: DateTime.utc(2026, 12, 18),
  ),
  observedAtUtc: _observed,
  finality: RateFinality.finalized,
);

Object? _scalar(Database db, String statement) {
  final rows = db.select(statement);
  return rows.isEmpty ? null : rows.single.columnAt(0);
}

void main() {
  late Directory dir;
  late String path;
  setUp(() {
    final scratch = Platform.environment['BAGATELLE_TEST_SCRATCH'];
    dir = (scratch == null ? Directory.systemTemp : Directory(scratch))
        .createTempSync('pricer-sqlite-');
    addTearDown(() => dir.deleteSync(recursive: true));
    path = '${dir.path}/pricer.sqlite';
  });

  test(
    'upgrades an encrypted v1 store and honors Retry-After across reopens',
    () async {
      final key = _key(0x5a);
      final old = openNativePricerCache(path, key);
      final quote = _quote('42');
      old.writeSpot(Currency.jpy, (snapshot: quote, expiresAtUtc: _observed));
      old.writeHistorical(Currency.jpy, _minute, quote);
      old.close();
      final legacy = sqlite3.open(path);
      final probe = sqlite3.openInMemory();
      try {
        configureSqlite3Mc(
          key,
          probeScalar: (sql) => _scalar(probe, sql),
          queryScalar: (sql) => _scalar(legacy, sql),
        );
        legacy.execute('DROP TABLE IF EXISTS source_cooldowns;');
        legacy.execute('UPDATE pricer_meta SET schema_version = 1;');
      } finally {
        probe.close();
        legacy.close();
      }

      var now = _observed;
      var requests = 0;
      var failure = true;
      final client = MockClient((request) async {
        requests++;
        if (failure) {
          return http.Response('', 429, headers: {'retry-after': '120'});
        }
        if (request.method == 'POST') {
          return http.Response(
            '{"jsonrpc":"2.0","id":"getRate","result":{"indexPrice":4200,'
            '"precision":2,"createdAt":"${now.toIso8601String()}"}}',
            200,
          );
        }
        return http.Response(
          '{"base":"USD","date":"2026-12-21","rates":{"JPY":151}}',
          200,
        );
      });
      addTearDown(client.close);

      Future<void> withCache(
        Future<void> Function(PricerRepository, NativePriceCache) test,
      ) async {
        final cache = openNativePricerCache(path, key);
        try {
          await test(
            PricerRepository(
              bull: BullBitcoinPriceClient(client, now: () => now),
              forex: ForexCascadeClient(client, now: () => now),
              cache: cache,
              now: () => now,
            ),
            cache,
          );
        } finally {
          cache.close();
        }
      }

      await withCache((repo, cache) async {
        expect(
          (await repo.resolveHistoricalAtT0(
            Currency.jpy,
            utcMinute: _minute,
          ))?.btcToFiat,
          quote.btcToFiat,
        );
        expect(
          (await repo.resolveSpot(Currency.jpy))?.finality,
          RateFinality.provisional,
        );
        expect(
          (await repo.resolveSpot(Currency.jpy))?.finality,
          RateFinality.provisional,
        );
        expect(requests, 1);
        expect(cache.readCooldown('provider:bullbitcoin'), (
          failureCount: 1,
          retryAtUtc: _observed.add(const Duration(minutes: 2)),
        ));
      });
      now = now.add(const Duration(seconds: 119));
      await withCache((repo, cache) async {
        expect(
          (await repo.resolveSpot(Currency.jpy))?.finality,
          RateFinality.provisional,
        );
        expect(requests, 1);
        await expectLater(
          repo.resolveHistoricalAtT0(Currency.eur, utcMinute: _minute - 1),
          throwsA(isA<RateSourceException>()),
        );
        expect(requests, 1);
      });
      now = now.add(const Duration(seconds: 1));
      failure = false;
      await withCache((repo, cache) async {
        expect(
          (await repo.resolveSpot(Currency.jpy))?.finality,
          RateFinality.finalized,
        );
        expect(requests, 3);
        expect(cache.readCooldown('provider:bullbitcoin'), isNull);
      });
    },
  );

  test('reopens exact encrypted quotes, and fails before migrations with another key', () {
    final key = _key(0x5a);
    final quote = _quote('9007199254740993.1234567890123');
    final expires = _observed.add(const Duration(minutes: 5));
    final initial = openNativePricerCache(path, key);
    try {
      initial.writeSpot(Currency.jpy, (snapshot: quote, expiresAtUtc: expires));
      initial.writeHistorical(Currency.jpy, _minute, quote);
    } finally {
      initial.close();
    }
    final file = File(path).openSync();
    try {
      expect(
        file.readSync(16),
        isNot(orderedEquals('SQLite format 3\x00'.codeUnits)),
      );
    } finally {
      file.closeSync();
    }
    expect(
      () => openNativePricerCache(path, _key(0x6b)).close(),
      throwsA(
        isA<SqliteException>().having(
          (error) => error.resultCode,
          'result code',
          SqlError.SQLITE_NOTADB,
        ),
      ),
    );
    final reopened = openNativePricerCache(path, key);
    try {
      final spot = reopened.readSpot(Currency.jpy);
      final history = reopened.readHistorical(Currency.jpy, _minute);
      expect(spot?.expiresAtUtc, expires);
      expect(spot?.snapshot.btcUsdLeg.rate, quote.btcUsdLeg.rate);
      expect(history?.btcToFiat, quote.btcToFiat);
      expect(history?.forexLeg.observedAtUtc, quote.forexLeg.observedAtUtc);
      expect(history?.finality, RateFinality.finalized);
    } finally {
      reopened.close();
    }
  });

  test(
    'replays migration and rejects historical replacement across handles',
    () {
      final key = _key(0x5a);
      final a = openNativePricerCache(path, key);
      addTearDown(a.close);
      final b = openNativePricerCache(path, key);
      addTearDown(b.close);
      final first = _quote('42.01');
      final second = _quote('100.02');
      a.writeHistorical(Currency.jpy, _minute, first);
      final winner = b.writeHistorical(Currency.jpy, _minute, second);
      expect(winner.btcUsdLeg.rate, first.btcUsdLeg.rate);
      expect(b.readHistorical(Currency.jpy, _minute + 1), isNull);
      expect(b.readHistorical(Currency.usd, _minute), isNull);
    },
  );

  test(
    'pricer writes while a separately keyed ledger writer holds its lock',
    () {
      final ledgerPath = '${dir.path}/ledger.sqlite';
      final ledger = sqlite3.open(ledgerPath);
      addTearDown(ledger.close);
      final probe = sqlite3.openInMemory();
      try {
        configureSqlite3Mc(
          _key(0x6b),
          probeScalar: (sql) => _scalar(probe, sql),
          queryScalar: (sql) => _scalar(ledger, sql),
        );
      } finally {
        probe.close();
      }
      ledger.execute('PRAGMA journal_mode = WAL;');
      ledger.execute('CREATE TABLE proof (id INTEGER NOT NULL);');
      final cache = openNativePricerCache(path, _key(0x5a));
      addTearDown(cache.close);
      ledger.execute('BEGIN IMMEDIATE;');
      try {
        ledger.execute('INSERT INTO proof (id) VALUES (123);');
        cache.writeHistorical(Currency.jpy, _minute, _quote('42.01'));
      } finally {
        ledger.execute('ROLLBACK;');
      }
      expect(_scalar(ledger, 'SELECT count(*) FROM proof;'), 0);
      expect(
        cache.readHistorical(Currency.jpy, _minute)?.btcUsdLeg.rate.toString(),
        '42.01',
      );
    },
  );
}
