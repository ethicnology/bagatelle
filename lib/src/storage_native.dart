import 'dart:io';

import 'package:ledger/ledger.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pricer/pricer.dart';
import 'package:secrets/secrets.dart';
import 'package:sync/sync.dart';

import 'storage.dart';

Future<AppStorage> openStorage(
  String? directory, {
  bool waitForWriter = false,
}) async {
  final secrets = await openSecretsStore();
  if (!secrets.isPersistent) {
    secrets.close();
    return AppStorage.memory();
  }
  final keys = BagatelleKeyManager(secrets);
  LedgerDatabase? ledger;
  NativePriceCache? prices;
  try {
    final support = directory == null
        ? await getApplicationSupportDirectory()
        : Directory(directory);
    await support.create(recursive: true);
    String path(String name) => '${support.path}${Platform.pathSeparator}$name';
    final ledgerKey = await keys.getOrCreateDatabaseKey(DatabaseSlot.ledger);
    final bytes = ledgerKey.copyBytes();
    try {
      ledger = await LedgerDatabase.openNative(path('ledger.sqlite'), bytes);
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
    prices = openNativePricerCache(
      path('pricer.sqlite'),
      await keys.getOrCreateDatabaseKey(DatabaseSlot.pricer),
    );
    return AppStorage(
      secrets: secrets,
      ledger: LedgerRepository(ledger),
      sync: await SyncStore.openNative(path('sync.sqlite'), keys),
      prices: prices,
    );
  } on Object {
    prices?.close();
    await ledger?.close();
    secrets.close();
    rethrow;
  }
}
