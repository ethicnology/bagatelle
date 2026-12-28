import 'dart:js_interop';
import 'dart:typed_data';

@JS('navigator.share')
external JSFunction? get _navigatorShare;

@JS('__bagatelleCopyText')
external JSPromise<JSAny?> _copy(JSString text);

@JS('__bagatelleDownloadBackup')
external void _downloadBackup(JSUint8Array bytes, JSString name);

bool get platformCanShareSummary => _navigatorShare != null;

const platformIsAndroid = false;

Future<void> platformSetInviteProtected(bool protected) async {}

Future<void> platformCopySensitive(String text) => platformCopy(text);

Future<void> platformWriteBackup(String path, Uint8List bytes) =>
    throw UnsupportedError('Direct file writes are not available on Web');

Future<void> platformRemovePickedBackupCopy(String path) async {}

Future<void> platformCopy(String text) async {
  await _copy(text.toJS).toDart;
}

void platformDownloadBackup(Uint8List bytes, String name) =>
    _downloadBackup(bytes.toJS, name.toJS);
