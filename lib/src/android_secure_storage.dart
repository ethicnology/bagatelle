import 'package:flutter/services.dart';

const _channel = MethodChannel('org.ethicnology.bagatelle/secure_storage');

Future<void> flushAndroidSecureStorage() async {
  if (await _channel.invokeMethod<bool>('flush') != true) {
    throw StateError('Android secure storage was not committed');
  }
}
