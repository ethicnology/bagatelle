import 'dart:io';

import 'native_secrets_store.dart';
import 'secrets_store.dart';

Future<SecretsStore> openSecretsStore({
  Future<void> Function()? androidBarrier,
}) async {
  if (Platform.isLinux && !await _linuxSecretServiceAvailable()) {
    return InMemorySecretsStore();
  }
  return NativeSecretsStore(androidBarrier: androidBarrier);
}

Future<bool> _linuxSecretServiceAvailable() async {
  final address = Platform.environment['DBUS_SESSION_BUS_ADDRESS']?.trim();
  if (address == null || address.isEmpty) {
    return false;
  }
  Future<ProcessResult> call(String path, String method, List<String> args) =>
      Process.run('gdbus', [
        'call',
        '--address',
        address,
        '--timeout',
        '3',
        '--dest',
        'org.freedesktop.secrets',
        '--object-path',
        path,
        '--method',
        method,
        ...args,
      ]);

  try {
    // An activatable or owned name says nothing about collection readiness.
    // This read-only probe never asks libsecret to create or unlock a keyring.
    final alias = await call(
      '/org/freedesktop/secrets',
      'org.freedesktop.Secret.Service.ReadAlias',
      ['default'],
    );
    if (alias.exitCode != 0) return false;
    final collection = RegExp(r"^\(objectpath '(/[A-Za-z0-9_/]+)',\)$")
        .firstMatch('${alias.stdout}'.trim())
        ?.group(1);
    if (collection == null) return false;
    final locked = await call(
      collection,
      'org.freedesktop.DBus.Properties.Get',
      ['org.freedesktop.Secret.Collection', 'Locked'],
    );
    return locked.exitCode == 0 && '${locked.stdout}'.trim() == '(<false>,)';
  } on ProcessException {
    // Do not call libsecret when the session bus cannot be checked safely.
    return false;
  }
}
