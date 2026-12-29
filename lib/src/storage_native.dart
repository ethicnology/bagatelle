import 'dart:io';

import 'package:ledger/ledger.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pricer/pricer.dart';
import 'package:secrets/secrets.dart';
import 'package:sync/sync.dart';

import 'android_invite_links.dart';
import 'android_secure_storage.dart';
import 'storage.dart';

Future<String? Function()> _initialInviteInbox() async => oneShotFragment(
  Platform.isAndroid ? await consumeInitialAndroidInvite() : null,
);

Future<AppStorage> openStorage(
  String? directory, {
  bool waitForWriter = false,
}) async {
  final secrets = await openSecretsStore(
    androidBarrier: Platform.isAndroid ? flushAndroidSecureStorage : null,
  );
  if (!secrets.isPersistent) {
    secrets.close();
    return AppStorage.memory(
      consumeInitialFragment: await _initialInviteInbox(),
    );
  }
  final keys = BagatelleKeyManager(secrets);
  LedgerDatabase? ledger;
  NativePriceCache? prices;
  SyncStore? sync;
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
    sync = await SyncStore.openNative(path('sync.sqlite'), keys);
    return AppStorage(
      secrets: secrets,
      ledger: LedgerRepository(ledger),
      sync: sync,
      prices: prices,
      consumeInitialFragment: await _initialInviteInbox(),
    );
  } on Object {
    prices?.close();
    await sync?.close();
    await ledger?.close();
    secrets.close();
    rethrow;
  }
}
