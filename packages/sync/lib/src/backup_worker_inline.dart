Future<T> runBackupDecode<T>(T Function() decode) => Future.sync(decode);
