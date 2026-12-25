import 'dart:typed_data';

/// A database key validated before opening a native database.
final class DatabaseKey32 {
  factory DatabaseKey32(Uint8List bytes) {
    if (bytes.length != 32) {
      throw ArgumentError('Expected a 32-byte database key');
    }
    return DatabaseKey32._(
      bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join(),
    );
  }

  DatabaseKey32._(this._hex);

  final String _hex;

  /// Returns an independent copy for adapters importing raw database keys.
  Uint8List copyBytes() => Uint8List.fromList([
    for (var i = 0; i < _hex.length; i += 2)
      int.parse(_hex.substring(i, i + 2), radix: 16),
  ]);
}

/// Keys a freshly opened native handle before any schema access or migration.
///
/// The native SQLite3MC release gate requires `SELECT sqlite3mc_version()`
/// to return a version starting with `SQLite3 Multiple Ciphers`, verified
/// selection via `PRAGMA cipher = 'chacha20'`, and a forced schema read that
/// fails with `SQLITE_NOTADB` when given the wrong key to an encrypted file.
///
/// [probeScalar] runs the version query on a disposable in-memory connection
/// from the same SQLite build. Even a table-free `SELECT` on an existing
/// encrypted file attempts to read its schema before the key is installed.
///
/// [queryScalar] runs the given SQL and returns the first column of its only
/// row, or null for no rows. It must not log SQL: the key pragma contains secret
/// material. The caller must close the handle on any failure, without retrying
/// in plaintext.
void configureSqlite3Mc(
  DatabaseKey32 key, {
  required Object? Function(String sql) probeScalar,
  required Object? Function(String sql) queryScalar,
}) {
  const unavailable = 'SQLite3 Multiple Ciphers unavailable; refusing to open';
  final Object? version;
  try {
    version = probeScalar('SELECT sqlite3mc_version();');
  } on Object {
    throw StateError(unavailable);
  }
  if (version is! String || !version.startsWith('SQLite3 Multiple Ciphers')) {
    throw StateError(unavailable);
  }

  queryScalar("PRAGMA cipher = 'chacha20';");
  if (queryScalar('PRAGMA cipher;') != 'chacha20') {
    throw StateError('SQLite did not select the chacha20 cipher');
  }
  final Object? keyed;
  try {
    // The only interpolated data is exactly 64 lowercase hex characters.
    keyed = queryScalar("PRAGMA hexkey = '${key._hex}';");
  } on Object {
    // SQLite exceptions can include the attempted SQL, including the key.
    throw StateError('SQLite rejected key initialization');
  }
  if (keyed != 'ok') throw StateError('SQLite rejected key initialization');
  // A wrong key must fail before the caller can run any other statements.
  queryScalar('SELECT count(*) FROM sqlite_master;');
}
