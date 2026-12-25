import 'package:drift/drift.dart';
import 'package:primitives/primitives.dart';

QueryExecutor openNativeSyncMemory() => throw UnsupportedError('Native SQLite');

QueryExecutor openNativeSync(
  String path,
  DatabaseKey32 key, {
  required bool worker,
}) => throw UnsupportedError('Native SQLite');
