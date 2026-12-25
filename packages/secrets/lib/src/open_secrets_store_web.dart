import 'secrets_store.dart';
import 'web_indexed_db_crypto_store.dart';

Future<SecretsStore> openSecretsStore() => WebIndexedDbCryptoStore.open();
