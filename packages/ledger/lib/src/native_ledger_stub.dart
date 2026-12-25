import 'package:drift/drift.dart';

QueryExecutor openNativeLedger(
  String path,
  Uint8List key32, {
  required bool worker,
}) => throw UnsupportedError('Encrypted native ledger files require dart:io');
