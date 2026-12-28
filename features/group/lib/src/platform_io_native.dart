import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

bool get platformIsAndroid => Platform.isAndroid;

const _invitePrivacy = MethodChannel(
  'org.ethicnology.bagatelle/invite_privacy',
);

Future<void> platformSetInviteProtected(bool protected) async {
  if (defaultTargetPlatform != TargetPlatform.android) return;
  try {
    await _invitePrivacy.invokeMethod<void>('setProtected', protected);
  } on MissingPluginException {
    // Widget tests and embedding hosts need not register the Android channel.
  }
}

Future<void> platformCopySensitive(String text) =>
    _invitePrivacy.invokeMethod<void>('copySensitive', text);

Future<void> platformWriteBackup(String path, Uint8List bytes) async {
  await File(path).writeAsBytes(bytes, flush: true);
}

Future<void> platformRemovePickedBackupCopy(String path) async {
  try {
    final file = File(path);
    final parent = file.parent;
    final cache = await getTemporaryDirectory();
    // file_selector_android owns only these app-cache copies. Never delete
    // the original or a file from another cache location.
    if (await parent.parent.resolveSymbolicLinks() !=
            await cache.resolveSymbolicLinks() ||
        !RegExp(r'[/\\][0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$')
            .hasMatch(parent.path) ||
        await FileSystemEntity.type(parent.path, followLinks: false) !=
            FileSystemEntityType.directory ||
        await FileSystemEntity.type(path, followLinks: false) !=
            FileSystemEntityType.file) {
      return;
    }
    await file.delete();
    await parent.delete();
  } on Exception {
    // Best effort: a cache cleanup error must not hide the import result.
  }
}

bool get platformCanShareSummary => switch (defaultTargetPlatform) {
  TargetPlatform.android || TargetPlatform.iOS || TargetPlatform.macOS => true,
  _ => false,
};

Future<void> platformCopy(String text) =>
    Clipboard.setData(ClipboardData(text: text));

void platformDownloadBackup(Uint8List bytes, String name) =>
    throw UnsupportedError('Browser download is not available on native');
