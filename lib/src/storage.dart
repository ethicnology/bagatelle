import 'package:ledger/ledger.dart';
import 'package:pricer/pricer.dart';
import 'package:secrets/secrets.dart';
import 'package:sync/sync.dart';

enum WriterLockStatus { notApplicable, held, busy, unavailable }

String? Function() oneShotFragment(String? pending) => () {
  final fragment = pending;
  pending = null;
  return fragment;
};

String? _noFragment() => null;

final class BrowserCapabilities {
  const BrowserCapabilities({
    this.secureContext = false,
    this.subtleCrypto = false,
    this.indexedDb = false,
    this.webLocks = false,
    this.opfs = false,
  });

  final bool secureContext;
  final bool subtleCrypto;
  final bool indexedDb;
  final bool webLocks;
  final bool opfs;
}

final class AppStorage {
  AppStorage({
    required this.secrets,
    required this.ledger,
    required this.sync,
    required this.prices,
    this.consumeInitialFragment = _noFragment,
    this.capabilities,
    this.lock = WriterLockStatus.notApplicable,
    this.release,
  });

  factory AppStorage.memory({
    String? Function() consumeInitialFragment = _noFragment,
    BrowserCapabilities? capabilities,
    WriterLockStatus lock = WriterLockStatus.notApplicable,
  }) => AppStorage(
    secrets: InMemorySecretsStore(),
    ledger: MemoryLedgerStore(),
    sync: SyncStore.memory(),
    prices: InMemoryPriceCache(),
    consumeInitialFragment: consumeInitialFragment,
    capabilities: capabilities,
    lock: lock,
  );

  final SecretsStore secrets;
  final GroupLedgerStore ledger;
  final SyncStore sync;
  final PriceCache prices;
  final String? Function() consumeInitialFragment;
  final BrowserCapabilities? capabilities;
  final WriterLockStatus lock;
  final Future<void> Function()? release;

  Future<void> close() async {
    try {
      await Future.wait([sync.close(), ledger.close()]);
    } finally {
      try {
        if (prices case final NativePriceCache cache) cache.close();
        if (prices case final SnapshotPriceCache cache) await cache.close();
      } finally {
        secrets.close();
        await release?.call();
      }
    }
  }
}
