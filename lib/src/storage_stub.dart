import 'storage.dart';

Future<AppStorage> openStorage(String? directory) async => AppStorage.memory();
