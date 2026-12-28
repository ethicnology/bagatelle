import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:ledger/ledger.dart';
import 'package:pricer/pricer.dart';
import 'package:secrets/secrets.dart';
import 'package:sync/sync.dart';
import 'package:web/web.dart' as web;
import 'package:webcrypto/webcrypto.dart';

import 'storage.dart';

@JS('__bagatelleConsumeInitialFragment')
external JSString? _consumeFragment();

@JS('__bagatelleProbeWebCapabilities')
external _Capabilities _probe();

@JS('__bagatelleRequestWriterHandoff')
external web.AbortSignal _requestWriterHandoff();

extension type _Capabilities(JSObject _) implements JSObject {
  external bool get secureContext;
  external bool get subtleCrypto;
  external bool get indexedDb;
  external bool get webLocks;
  external bool get opfs;
}

Future<AppStorage> openStorage(
  String? directory, {
  bool waitForWriter = false,
}) async {
  final consumeInitialFragment = oneShotFragment(_consumeFragment()?.toDart);
  final probed = _probe();
  final capabilities = BrowserCapabilities(
    secureContext: probed.secureContext,
    subtleCrypto: probed.subtleCrypto,
    indexedDb: probed.indexedDb,
    webLocks: probed.webLocks,
    opfs: probed.opfs,
  );
  if (!capabilities.subtleCrypto || !capabilities.indexedDb) {
    return AppStorage.memory(
      consumeInitialFragment: consumeInitialFragment,
      capabilities: capabilities,
      lock: WriterLockStatus.unavailable,
    );
  }
  final lease = capabilities.webLocks
      ? await _acquireLock(waitForWriter: waitForWriter)
      : null;
  final lock = lease?.status ?? WriterLockStatus.unavailable;
  AppStorage memory([WriterLockStatus? status]) => AppStorage.memory(
    consumeInitialFragment: consumeInitialFragment,
    capabilities: capabilities,
    lock: status ?? lock,
  );
  if (lock != WriterLockStatus.held) return memory();
  SecretsStore? secrets;
  try {
    final store = secrets = await openSecretsStore();
    if (!store.isPersistent) {
      store.close();
      await lease!.release();
      return memory(WriterLockStatus.unavailable);
    }
    final keys = BagatelleKeyManager(store);
    final ledgerBlob = await _EncryptedBlob.open(
      store,
      keys,
      DatabaseSlot.ledger,
    );
    final syncBlob = await _EncryptedBlob.open(store, keys, DatabaseSlot.sync);
    final pricesBlob = await _EncryptedBlob.open(
      store,
      keys,
      DatabaseSlot.pricer,
    );
    final snapshot = await ledgerBlob.read();
    final syncSnapshot = await syncBlob.read();
    // The authenticated blob contains only operations verified before storage.
    final ledger = snapshot == null
        ? MemoryLedgerStore(
            persist: ledgerBlob.write,
            readPersisted: ledgerBlob.read,
          )
        : MemoryLedgerStore.restore(
            snapshot,
            persist: ledgerBlob.write,
            readPersisted: ledgerBlob.read,
            trustedPreverified: true,
          );
    if (snapshot == null) await ledgerBlob.write(ledger.snapshot());
    return AppStorage(
      secrets: store,
      ledger: ledger,
      sync: SyncStore.memory(
        initial: syncSnapshot == null
            ? const {}
            : (jsonDecode(syncSnapshot) as Map<String, Object?>).cast(),
        persist: (state) => syncBlob.write(jsonEncode(state)),
      ),
      prices: SnapshotPriceCache(
        initial: await pricesBlob.read(),
        persist: pricesBlob.write,
      ),
      consumeInitialFragment: consumeInitialFragment,
      capabilities: capabilities,
      lock: lock,
      release: lease!.release,
    );
  } on Object {
    secrets?.close();
    await lease!.release();
    rethrow;
  }
}

Future<({WriterLockStatus status, Future<void> Function() release})>
_acquireLock({required bool waitForWriter}) async {
  final granted = Completer<WriterLockStatus>();
  final hold = Completer<JSAny?>();
  try {
    final signal = waitForWriter ? _requestWriterHandoff() : null;
    final request = web.window.navigator.locks
        .request(
          'bagatelle_tab_writer',
          signal == null
              ? web.LockOptions(ifAvailable: true)
              : web.LockOptions(signal: signal),
          ((web.Lock? lock) {
            if (lock == null) {
              granted.complete(WriterLockStatus.busy);
              return Future<JSAny?>.value().toJS;
            }
            granted.complete(WriterLockStatus.held);
            return hold.future.toJS;
          }).toJS,
        )
        .toDart
        .then<void>(
          (_) {},
          onError: (Object _, StackTrace _) {
            if (!granted.isCompleted) {
              granted.complete(
                signal?.aborted == true
                    ? WriterLockStatus.busy
                    : WriterLockStatus.unavailable,
              );
            }
          },
        );
    final status = await granted.future;
    return (
      status: status,
      release: () async {
        if (!hold.isCompleted) hold.complete(null);
        await request;
      },
    );
  } on Object {
    return (status: WriterLockStatus.unavailable, release: () async {});
  }
}

/// Store snapshots through the existing atomic IndexedDB secret-store
/// transactions, with separate database keys and authenticated framing.
final class _EncryptedBlob {
  _EncryptedBlob(this._store, this._key, this._entry);
  final SecretsStore _store;
  final AesGcmSecretKey _key;
  final String _entry;
  static const _nonceLength = 12;
  static const _tagLength = 16;

  static Future<_EncryptedBlob> open(
    SecretsStore store,
    BagatelleKeyManager keys,
    DatabaseSlot slot,
  ) async {
    final raw = (await keys.getOrCreateDatabaseKey(slot)).copyBytes();
    try {
      return _EncryptedBlob(
        store,
        await AesGcmSecretKey.importRawKey(raw),
        'db.v1/${slot.name}/snapshot',
      );
    } finally {
      raw.fillRange(0, raw.length, 0);
    }
  }

  Future<String?> read() async {
    final bytes = await _store.read(_entry);
    if (bytes == null) return null;
    if (bytes.length < _nonceLength + _tagLength) {
      throw const FormatException('Invalid stored database snapshot');
    }
    final plain = await _key.decryptBytes(
      bytes.sublist(_nonceLength),
      bytes.sublist(0, _nonceLength),
      additionalData: utf8.encode(_entry),
      tagLength: _tagLength * 8,
    );
    try {
      return utf8.decode(plain);
    } finally {
      plain.fillRange(0, plain.length, 0);
    }
  }

  Future<void> write(String data) async {
    final nonce = Uint8List(_nonceLength);
    fillRandomBytes(nonce);
    final plain = utf8.encode(data);
    try {
      final encrypted = await _key.encryptBytes(
        plain,
        nonce,
        additionalData: utf8.encode(_entry),
        tagLength: _tagLength * 8,
      );
      await _store.write(_entry, Uint8List.fromList([...nonce, ...encrypted]));
    } finally {
      plain.fillRange(0, plain.length, 0);
    }
  }
}
