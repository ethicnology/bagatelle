import 'dart:ffi';
import 'dart:io';
import 'dart:math';

import 'package:bagatelle/src/android_secure_storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:secrets/secrets.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:sync/sync.dart';

import 'native_database.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SizedBox.shrink());
  try {
    if (!const bool.fromEnvironment('BAGATELLE_SECURITY_PROBE') ||
        Abi.current() != Abi.androidArm64) {
      throw StateError('probe target is not enabled or is not Android ARM64');
    }
    await _qualify();
    debugPrint('BAGATELLE_ANDROID_SECURITY_GATE_OK');
  } finally {
    await SystemNavigator.pop();
  }
}

Future<void> _qualify() async {
  final support = await getApplicationSupportDirectory();
  final sandbox = await support.createTemp('cipher-probe-');
  final storage = NativeSecretsStore(androidBarrier: flushAndroidSecureStorage);
  final entry = sandbox.uri.pathSegments.where((part) => part.isNotEmpty).last;
  final random = Random.secure();
  final key = Uint8List.fromList(List.generate(32, (_) => random.nextInt(256)));
  final wrongKey = Uint8List.fromList(key)..[0] ^= 1;
  try {
    final path = '${sandbox.path}/proof.sqlite';
    final created = openNativeEncryptedDatabase(path, key);
    try {
      final version = created
          .select('SELECT sqlite3mc_version()')
          .single
          .columnAt(0);
      _check(
        version is String && version.startsWith('SQLite3 Multiple Ciphers'),
        'sqlite3mc vendor',
      );
      _check(
        created.select('PRAGMA journal_mode = WAL').single.columnAt(0) == 'wal',
        'WAL',
      );
      created.execute('CREATE TABLE proof (value TEXT NOT NULL)');
      created.execute("INSERT INTO proof VALUES ('encrypted')");
      _check(
        created.select('PRAGMA wal_checkpoint(TRUNCATE)').single['busy'] == 0,
        'WAL checkpoint',
      );
    } finally {
      created.close();
    }
    final file = File(path).openSync();
    try {
      final header = file.readSync(16);
      _check(
        header.length == 16 && !_equal(header, 'SQLite format 3\x00'.codeUnits),
        'encrypted header',
      );
    } finally {
      file.closeSync();
    }
    final reopened = openNativeEncryptedDatabase(path, key);
    try {
      _check(
        reopened.select('SELECT value FROM proof').single['value'] ==
            'encrypted',
        'correct-key reopen',
      );
    } finally {
      reopened.close();
    }
    try {
      openNativeEncryptedDatabase(path, wrongKey).close();
      throw StateError('wrong key opened the database');
    } on SqliteException catch (error) {
      _check(error.resultCode == SqlError.SQLITE_NOTADB, 'wrong-key SQL error');
    }

    await storage.write(entry, key);
    final restored = await storage.read(entry);
    try {
      _check(
        restored != null && _equal(restored, key),
        'secure storage round-trip',
      );
    } finally {
      restored?.fillRange(0, restored.length, 0);
    }
    await storage.delete(entry);
    _check(await storage.read(entry) == null, 'secure storage deletion');

    const pubkey =
        'f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f9';
    final codec = EnvelopeCodec(key);
    final body = Uint8List.fromList([1, 2, 3]);
    final sealed = await codec.sealLive(body, outerPubkeyHex: pubkey);
    final opened = await codec.open(
      sealed,
      expectedType: SyncPayloadType.live,
      outerPubkeyHex: pubkey,
      kind: liveKind,
    );
    _check(_equal(opened.body, body), 'native AEAD envelope round-trip');
  } finally {
    key.fillRange(0, key.length, 0);
    wrongKey.fillRange(0, wrongKey.length, 0);
    try {
      await storage.delete(entry);
    } finally {
      await sandbox.delete(recursive: true);
    }
  }
}

void _check(bool passed, String stage) {
  if (!passed) throw StateError('Android qualification failed: $stage');
}

bool _equal(List<int> a, List<int> b) =>
    a.length == b.length &&
    Iterable<int>.generate(a.length).every((i) => a[i] == b[i]);
