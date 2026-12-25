import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

bool get platformCanShareSummary => switch (defaultTargetPlatform) {
  TargetPlatform.android || TargetPlatform.iOS || TargetPlatform.macOS => true,
  _ => false,
};

Future<void> platformCopy(String text) =>
    Clipboard.setData(ClipboardData(text: text));

void platformDownloadBackup(Uint8List bytes, String name) =>
    throw UnsupportedError('Browser download is not available on native');
