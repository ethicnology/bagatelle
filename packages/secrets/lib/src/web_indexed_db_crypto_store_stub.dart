import 'secrets_store.dart';

/// Native builds have no IndexedDB, so this entry point is session-only.
abstract final class WebIndexedDbCryptoStore {
  static Future<SecretsStore> open({
    String databaseName = 'bagatelle.secrets.v1',
  }) async => InMemorySecretsStore();
}
