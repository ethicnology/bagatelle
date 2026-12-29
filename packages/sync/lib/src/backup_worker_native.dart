import 'dart:isolate';

Future<T> runBackupDecode<T>(T Function() decode) => Isolate.run(decode);
