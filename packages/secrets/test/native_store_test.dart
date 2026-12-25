@TestOn('vm')
library;

import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('native backend roundtrips through MockFlutterSecureStorage', () async {
    FlutterSecureStorage.setMockInitialValues({});
    const store = NativeSecretsStore();
    expect(store.isPersistent, isTrue);
    expect(store.durability, DurabilityState.savedLocally);
    expect(await store.read('fake'), isNull);
    final sample = Uint8List.fromList([0, 128, 255]);
    expect(await store.writeIfAbsent('fake', sample), isTrue);
    expect(await store.writeIfAbsent('fake', Uint8List(1)), isFalse);
    // Backend roundtrips must not depend on the host's real Linux keyring.
    expect(
      await const NativeSecretsStore().read('fake'),
      orderedEquals(sample),
    );
    await store.write('fake', Uint8List(2));
    expect(await store.read('fake'), orderedEquals([0, 0]));
    await store.delete('fake');
    expect(await store.read('fake'), isNull);
  });

  test(
    'unavailable browser store has only temporary session durability',
    () async {
      final store = await WebIndexedDbCryptoStore.open();
      expect(store, isA<InMemorySecretsStore>());
      expect(store.isPersistent, isFalse);
      expect(store.durability, DurabilityState.temporaryBrowserSession);
      await store.write('fake', Uint8List(1));
      store.close();
      expect(await store.read('fake'), isNull);
      expect(await (await WebIndexedDbCryptoStore.open()).read('fake'), isNull);
    },
  );
}
