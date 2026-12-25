import 'storage.dart';

Future<AppStorage> openStorage(
  String? directory, {
  bool waitForWriter = false,
}) async => AppStorage.memory();
