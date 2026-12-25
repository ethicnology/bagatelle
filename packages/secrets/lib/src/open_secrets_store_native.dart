import 'native_secrets_store.dart';
import 'secrets_store.dart';

Future<SecretsStore> openSecretsStore() async => const NativeSecretsStore();
