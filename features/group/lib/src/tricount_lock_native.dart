import 'dart:io';
import 'dart:isolate';
import 'dart:ui' show IsolateNameServer;

Future<Future<void> Function()?> tryTricountLock(
  String? syncPath,
  String ledger,
) async {
  final name = syncPath == null
      ? 'memory:$ledger'
      : '${await File(syncPath).resolveSymbolicLinks()}.tricount-lock';
  final registration = 'bagatelle/tricount/$name';
  final guard = RawReceivePort()..keepIsolateAlive = false;
  // POSIX record locks are process-owned and closing another descriptor can
  // release an existing lock. Gate entry before opening the file, including
  // callers in other Dart isolates of the app engine.
  if (!IsolateNameServer.registerPortWithName(guard.sendPort, registration)) {
    guard.close();
    return null;
  }
  void releaseGuard() {
    if (IsolateNameServer.lookupPortByName(registration) == guard.sendPort) {
      IsolateNameServer.removePortNameMapping(registration);
    }
    guard.close();
  }

  RandomAccessFile? file;
  try {
    if (syncPath != null) {
      file = await File(name).open(mode: FileMode.append);
      await file.lock(FileLock.exclusive);
    }
    return () async {
      try {
        await file?.close();
      } finally {
        releaseGuard();
      }
    };
  } on Object {
    try {
      await file?.close();
    } finally {
      releaseGuard();
    }
    return null;
  }
}
