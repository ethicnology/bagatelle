import 'dart:js_interop';

import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:web/web.dart' as web;

bool get isInsecureBrowser => !web.window.isSecureContext;

void Function() listenForNativeInvites(void Function(String) receive) => () {};

@JS('__bagatelleListenForWriterHandoff')
external JSFunction _listenForWriterHandoff(JSFunction listener);

void Function() listenForWriterHandoff(void Function() listener) {
  final cancel = _listenForWriterHandoff(listener.toJS);
  return () => cancel.callAsFunction();
}

void configurePlatformRoutes() {
  setUrlStrategy(_BagatelleUrlStrategy());
}

class _BagatelleUrlStrategy extends PathUrlStrategy {
  _BagatelleUrlStrategy() : super(BrowserPlatformLocation(), true);

  @override
  String getPath() {
    final location = Uri.parse(super.getPath());
    // Translate explicit hash routes on every history event, not just startup.
    return switch (location.fragment) {
      '/prototype' => '/prototype',
      '/' => '/',
      _ => super.getPath().split('#').first,
    };
  }
}
