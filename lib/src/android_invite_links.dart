import 'package:flutter/services.dart';

import 'invite_link.dart';

const _channel = MethodChannel('org.ethicnology.bagatelle/deeplink');

Future<String?> consumeInitialAndroidInvite() async {
  try {
    final link = await _channel.invokeMethod<String>('consumeInitialLink');
    return link == null ? null : inviteFragmentFromLink(link, allowQuery: true);
  } on MissingPluginException {
    return null;
  } on PlatformException {
    return null;
  }
}

void Function() listenForAndroidInvites(void Function(String) receive) {
  _channel.setMethodCallHandler((call) async {
    if (call.method != 'onLink') throw MissingPluginException();
    if (call.arguments case final String link) {
      final fragment = inviteFragmentFromLink(link, allowQuery: true);
      if (fragment != null) receive(fragment);
    }
    // Acknowledge the delivery even when the URI is not a v1 invite.
    return true;
  });
  return () => _channel.setMethodCallHandler(null);
}
