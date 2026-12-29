import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:group/group.dart';
import 'package:ledger/ledger.dart';
import 'package:secrets/secrets.dart';
import 'package:sync/sync.dart';

// Directory-backed keychain substitute for synthetic keys in the private
// process fixture. Both journals still use their encrypted native openers.
final class SharedFixtureSecrets extends SecretsStore {
  SharedFixtureSecrets(this.root);
  final Directory root;
  File _file(String key) =>
      File('${root.path}/secrets/${base64Url.encode(utf8.encode(key))}');

  @override
  bool get isPersistent => true;
  @override
  Future<Uint8List?> read(String key) async {
    final file = _file(key);
    return await file.exists() ? file.readAsBytes() : null;
  }

  @override
  Future<void> write(String key, Uint8List value) =>
      _file(key).writeAsBytes(value, flush: true);

  @override
  Future<bool> writeIfAbsent(String key, Uint8List value) async {
    if (await _file(key).exists()) return false;
    await write(key, value);
    return true;
  }

  @override
  Future<void> delete(String key) async {
    final file = _file(key);
    if (await file.exists()) await file.delete();
  }

  @override
  void close() {}
}

Future<({GroupWorkspace workspace, LedgerRepository ledger, SyncStore sync})>
openSharedFixture(
  Directory root, {
  GroupLedgerStore Function(LedgerRepository)? wrap,
}) async {
  final secrets = SharedFixtureSecrets(root);
  final keys = BagatelleKeyManager(secrets);
  final key = (await keys.getOrCreateDatabaseKey(DatabaseSlot.ledger))
      .copyBytes();
  final LedgerRepository ledger;
  try {
    ledger = LedgerRepository(
      await LedgerDatabase.openNative('${root.path}/ledger.sqlite', key),
    );
  } finally {
    key.fillRange(0, key.length, 0);
  }
  final sync = await SyncStore.openNative('${root.path}/sync.sqlite', keys);
  final workspace = GroupWorkspace(
    ledger: wrap?.call(ledger) ?? ledger,
    secrets: secrets,
    keys: keys,
    syncStore: sync,
    historicalQuote: (_, _) async => null,
    spotQuote: (_) async => null,
    inviteBase: Uri.parse('bagatelle://invite'),
    syncDebounce: const Duration(hours: 1),
  );
  return (workspace: workspace, ledger: ledger, sync: sync);
}
