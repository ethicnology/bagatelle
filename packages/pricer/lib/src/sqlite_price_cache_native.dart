import 'dart:convert';
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:primitives/primitives.dart';
import 'package:sqlite3/sqlite3.dart';

import 'price_cache.dart';
import 'rate_payload.dart';

/// Opens an app-owned `pricer.sqlite` with the dedicated pricer key.
///
/// The caller must close the cache and must not pass another database's key.
NativePriceCache openNativePricerCache(String path, DatabaseKey32 key) =>
    _SqlitePriceCache.open(path, key);

final class _SqlitePriceCache implements NativePriceCache {
  _SqlitePriceCache._(this._db);

  factory _SqlitePriceCache.open(String path, DatabaseKey32 key) {
    final file = File(path);
    final created = !file.existsSync();
    if (created) file.createSync(exclusive: true);
    Database? db;
    try {
      final handle = db = sqlite3.open(path, mode: OpenMode.readWrite);
      configureSqlite3Mc(
        key,
        probeScalar: (sql) {
          final probe = sqlite3.openInMemory();
          try {
            return _scalar(probe, sql);
          } finally {
            probe.close();
          }
        },
        queryScalar: (sql) => _scalar(handle, sql),
      );
      handle.execute('PRAGMA busy_timeout = 5000;');
      if (_scalar(handle, 'PRAGMA journal_mode = WAL;') != 'wal') {
        throw StateError('Could not enable WAL for pricer.sqlite');
      }
      handle.execute('PRAGMA synchronous = NORMAL;');
      _migrate(handle);
      return _SqlitePriceCache._(handle);
    } on Object {
      db?.close();
      if (created && file.existsSync() && file.lengthSync() == 0) {
        file.deleteSync();
      }
      rethrow;
    }
  }

  final Database _db;

  @override
  void close() => _db.close();

  static void _migrate(Database db) {
    db.execute('BEGIN IMMEDIATE;');
    try {
      db.execute('''
        CREATE TABLE IF NOT EXISTS pricer_meta (
          id INTEGER PRIMARY KEY CHECK (id = 1),
          schema_version INTEGER NOT NULL
        );
        INSERT INTO pricer_meta VALUES (1, 2) ON CONFLICT(id) DO NOTHING;
      ''');
      final version = _scalar(
        db,
        'SELECT schema_version FROM pricer_meta WHERE id = 1;',
      );
      if (version != 1 && version != 2) {
        throw StateError('Unsupported pricer cache schema');
      }
      db.execute('''
        CREATE TABLE IF NOT EXISTS spot_quotes (
          fiat_code TEXT PRIMARY KEY NOT NULL,
          observed_at_ms INTEGER NOT NULL,
          expires_at_ms INTEGER NOT NULL,
          snapshot TEXT NOT NULL
        );
        CREATE TABLE IF NOT EXISTS historical_rates (
          fiat_code TEXT NOT NULL,
          canonical_utc_bucket_min INTEGER NOT NULL,
          snapshot TEXT NOT NULL,
          PRIMARY KEY (fiat_code, canonical_utc_bucket_min)
        );
        CREATE TABLE IF NOT EXISTS source_cooldowns (
          scope_key TEXT PRIMARY KEY NOT NULL,
          failure_count INTEGER NOT NULL,
          retry_after_ms INTEGER NOT NULL
        );
        UPDATE pricer_meta SET schema_version = 2
          WHERE id = 1 AND schema_version = 1;
      ''');
      db.execute('COMMIT;');
    } on Object {
      db.execute('ROLLBACK;');
      rethrow;
    }
  }

  @override
  SourceCooldown? readCooldown(String scope) {
    final rows = _db.select(
      'SELECT failure_count, retry_after_ms FROM source_cooldowns WHERE scope_key = ?;',
      [scope],
    );
    if (rows.isEmpty) return null;
    final row = rows.single;
    return (
      failureCount: row['failure_count'] as int,
      retryAtUtc: DateTime.fromMillisecondsSinceEpoch(
        row['retry_after_ms'] as int,
        isUtc: true,
      ),
    );
  }

  @override
  void writeCooldown(String scope, SourceCooldown cooldown) => _db.execute(
    '''
    INSERT INTO source_cooldowns (scope_key, failure_count, retry_after_ms)
    VALUES (?, ?, ?)
    ON CONFLICT(scope_key) DO UPDATE SET
      failure_count = excluded.failure_count,
      retry_after_ms = excluded.retry_after_ms;
    ''',
    [scope, cooldown.failureCount, cooldown.retryAtUtc.millisecondsSinceEpoch],
  );

  @override
  void clearCooldown(String scope) =>
      _db.execute('DELETE FROM source_cooldowns WHERE scope_key = ?;', [scope]);

  @override
  CachedSpotQuote? readSpot(Currency fiat) {
    final rows = _db.select(
      'SELECT expires_at_ms, snapshot FROM spot_quotes WHERE fiat_code = ?;',
      [fiat.code],
    );
    if (rows.isEmpty) return null;
    final row = rows.single;
    return (
      snapshot: _readSnapshot(row['snapshot'] as String),
      expiresAtUtc: DateTime.fromMillisecondsSinceEpoch(
        row['expires_at_ms'] as int,
        isUtc: true,
      ),
    );
  }

  @override
  void writeSpot(Currency fiat, CachedSpotQuote quote) {
    checkCacheSnapshot(fiat, quote.snapshot);
    _db.execute(
      '''
      INSERT INTO spot_quotes (fiat_code, observed_at_ms, expires_at_ms, snapshot)
      VALUES (?, ?, ?, ?)
      ON CONFLICT(fiat_code) DO UPDATE SET
        observed_at_ms = excluded.observed_at_ms,
        expires_at_ms = excluded.expires_at_ms,
        snapshot = excluded.snapshot
      WHERE excluded.observed_at_ms >= spot_quotes.observed_at_ms;
    ''',
      [
        fiat.code,
        quote.snapshot.observedAtUtc.millisecondsSinceEpoch,
        quote.expiresAtUtc.millisecondsSinceEpoch,
        _writeSnapshot(quote.snapshot),
      ],
    );
  }

  @override
  RateSnapshot? readHistorical(Currency fiat, int utcMinute) {
    final rows = _db.select(
      'SELECT snapshot FROM historical_rates WHERE fiat_code = ? AND canonical_utc_bucket_min = ?;',
      [fiat.code, utcMinute],
    );
    return rows.isEmpty
        ? null
        : _readSnapshot(rows.single['snapshot'] as String);
  }

  @override
  RateSnapshot writeHistorical(
    Currency fiat,
    int utcMinute,
    RateSnapshot rate,
  ) {
    checkCacheSnapshot(fiat, rate);
    _db.execute(
      '''
      INSERT INTO historical_rates (fiat_code, canonical_utc_bucket_min, snapshot)
      VALUES (?, ?, ?) ON CONFLICT(fiat_code, canonical_utc_bucket_min) DO NOTHING;
    ''',
      [fiat.code, utcMinute, _writeSnapshot(rate)],
    );
    return readHistorical(fiat, utcMinute)!;
  }
}

Object? _scalar(Database db, String sql) {
  final rows = db.select(sql);
  return rows.isEmpty ? null : rows.single.columnAt(0);
}

String _writeSnapshot(RateSnapshot rate) {
  List<String> leg(RateLeg leg) => [
    leg.pair,
    leg.rate.toString(),
    leg.source,
    leg.observedAtUtc.toIso8601String(),
  ];
  return jsonEncode([
    leg(rate.btcUsdLeg),
    leg(rate.forexLeg),
    rate.observedAtUtc.toIso8601String(),
  ]);
}

RateSnapshot _readSnapshot(String encoded) {
  final values = jsonDecode(encoded) as List<Object?>;
  RateLeg leg(Object? record) {
    final fields = record as List<Object?>;
    return RateLeg(
      pair: fields[0] as String,
      rate: Decimal.parse(fields[1] as String),
      source: fields[2] as String,
      observedAtUtc: wireInstant(fields[3]),
    );
  }

  return RateSnapshot(
    btcUsdLeg: leg(values[0]),
    forexLeg: leg(values[1]),
    observedAtUtc: wireInstant(values[2]),
    finality: RateFinality.finalized,
  );
}
