import 'dart:io';

import 'native_secrets_store.dart';
import 'secrets_store.dart';

Future<SecretsStore> openSecretsStore() async {
  if (Platform.isLinux && !await _linuxSecretServiceAvailable()) {
    return InMemorySecretsStore();
  }
  return const NativeSecretsStore();
}

Future<bool> _linuxSecretServiceAvailable() async {
  if (Platform.environment['DBUS_SESSION_BUS_ADDRESS']?.isNotEmpty != true) {
    return false;
  }
  Future<ProcessResult> call(String method, [List<String> args = const []]) =>
      Process.run('gdbus', [
        'call',
        '--session',
        '--timeout',
        '3',
        '--dest',
        'org.freedesktop.DBus',
        '--object-path',
        '/org/freedesktop/DBus',
        '--method',
        'org.freedesktop.DBus.$method',
        'org.freedesktop.secrets',
        ...args,
      ]);
  Future<bool> hasOwner() async {
    final result = await call('NameHasOwner');
    return result.exitCode == 0 && '${result.stdout}'.trim() == '(true,)';
  }

  try {
    if (await hasOwner()) return true;
    final result = await call('StartServiceByName', ['0']);
    return result.exitCode == 0 && await hasOwner();
  } on ProcessException {
    // Do not call libsecret when the session bus cannot be checked safely.
    return false;
  }
}
