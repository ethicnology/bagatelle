import 'package:flutter/foundation.dart';
import 'package:group/group.dart';
import 'package:http/http.dart' as http;
import 'package:ledger/ledger.dart';
import 'package:pricer/pricer.dart';
import 'package:secrets/secrets.dart';
import 'package:sync/sync.dart';

import 'src/invite_link.dart';
import 'src/storage.dart';
import 'src/storage_stub.dart'
    if (dart.library.io) 'src/storage_native.dart'
    if (dart.library.js_interop) 'src/storage_web.dart'
    as platform;

export 'src/storage.dart' show BrowserCapabilities, WriterLockStatus;

const _configuredWebOrigin = String.fromEnvironment('BAGATELLE_WEB_ORIGIN');

const defaultGroupRelayUrls = [
  'wss://nos.lol',
  'wss://relay.primal.net',
  'wss://offchain.pub',
  'wss://relay.nostr.net',
  'wss://nostr.data.haus',
];

final class AppDependencies {
  AppDependencies._(
    this._storage,
    this.secretsStore,
    this.keyManager,
    this.pricer,
    this.workspace,
    this._http,
    this.consumeInitialFragment,
  );

  final AppStorage _storage;
  final SecretsStore secretsStore;
  final BagatelleKeyManager keyManager;
  final PricerRepository pricer;
  final GroupWorkspace workspace;
  final http.Client _http;
  final String? Function() consumeInitialFragment;
  final _disposal = <Future<void>>[];

  GroupLedgerStore get ledger => _storage.ledger;
  SyncStore get syncStore => _storage.sync;
  BrowserCapabilities? get webCapabilities => _storage.capabilities;
  WriterLockStatus get writerLock => _storage.lock;
  bool get isTemporarySession => workspace.temporary;
  bool get readOnly => writerLock == WriterLockStatus.busy;

  static Future<AppDependencies> open({
    bool inMemory = false,
    bool demo = false,
    bool waitForWriter = false,
    String? directory,
    String? initialFragment,
    http.Client? httpClient,
    HistoricalQuote? historicalQuote,
    SpotQuote? spotQuote,
    DateTime Function()? clock,
  }) async {
    final inviteBase = resolveInviteBase(
      configuredWebOrigin: _configuredWebOrigin,
      webLocation: kIsWeb ? Uri.base : null,
    );
    final override = initialFragment == null
        ? null
        : oneShotFragment(initialFragment);
    initialFragment = null;
    final storage = inMemory || demo
        ? AppStorage.memory()
        : await platform.openStorage(directory, waitForWriter: waitForWriter);
    if (override != null) storage.consumeInitialFragment();
    final client = httpClient ?? http.Client();
    final secrets = storage.secrets;
    final keys = BagatelleKeyManager(secrets);
    final pricer = PricerRepository(
      bull: BullBitcoinPriceClient(client, now: clock),
      forex: ForexCascadeClient(
        client,
        now: clock,
        staticFallback: kIsWeb
            ? StaticRatesFallbackClient(
                client,
                spotUri: Uri.base.resolve('rates.json'),
                historyUri: Uri.base.resolve('rates-history.json'),
              )
            : null,
      ),
      cache: storage.prices,
      now: clock,
    );
    final workspace = GroupWorkspace(
      ledger: storage.ledger,
      secrets: secrets,
      keys: keys,
      syncStore: storage.sync,
      historicalQuote:
          historicalQuote ??
          (demo
              ? (currency, minute) async => demoRate(
                  currency,
                  DateTime.fromMillisecondsSinceEpoch(
                    minute * 60000,
                    isUtc: true,
                  ),
                  spot: false,
                )
              : (currency, minute) =>
                    pricer.resolveHistoricalAtT0(currency, utcMinute: minute)),
      spotQuote:
          spotQuote ??
          (demo
              ? (currency) async => demoRate(
                  currency,
                  (clock ?? DateTime.now)().toUtc(),
                  spot: true,
                )
              : pricer.resolveSpot),
      spotQuoteCacheExpiry: spotQuote == null && !demo
          ? (currency) => storage.prices.readSpot(currency)?.expiresAtUtc
          : null,
      inviteBase: inviteBase,
      clock: clock,
      temporary: !secrets.isPersistent && !demo,
      demo: demo,
      defaultRelays: inMemory || demo || !secrets.isPersistent
          ? const []
          : defaultGroupRelayUrls.map(Uri.parse).toList(),
    );
    return AppDependencies._(
      storage,
      secrets,
      keys,
      pricer,
      workspace,
      client,
      override ?? storage.consumeInitialFragment,
    );
  }

  Future<void> dispose() {
    if (!readOnly) consumeInitialFragment();
    if (_disposal.isEmpty) _disposal.add(_close());
    return _disposal.single;
  }

  Future<void> _close() async {
    try {
      await workspace.dispose();
    } finally {
      try {
        await _storage.close();
      } finally {
        _http.close();
      }
    }
  }
}
