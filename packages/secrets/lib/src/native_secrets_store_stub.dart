import 'secrets_store.dart';

/// The native backend is not available in a browser.
abstract class NativeSecretsStore extends SecretsStore {
  factory NativeSecretsStore() =>
      throw UnsupportedError('Use the browser secrets store on Web');
}
