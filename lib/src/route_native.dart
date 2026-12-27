import 'package:flutter/foundation.dart';

import 'android_invite_links.dart';

void configurePlatformRoutes() {}

bool get isInsecureBrowser => false;

void Function() listenForWriterHandoff(void Function() listener) => () {};

void Function() listenForNativeInvites(void Function(String) receive) =>
    defaultTargetPlatform == TargetPlatform.android
    ? listenForAndroidInvites(receive)
    : () {};
