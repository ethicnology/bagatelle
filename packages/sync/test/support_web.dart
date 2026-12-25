import 'dart:js_interop';

import 'package:drift/wasm.dart';
import 'package:ledger/ledger.dart';
import 'package:sqlite3/wasm.dart';

@JS('bagatelleTestWasmUrl')
external JSString get _wasmUrl;

Future<WasmSqlite3>? _instance;

Future<LedgerDatabase> openTestLedger() async {
  final sqlite = await (_instance ??= _load());
  return LedgerDatabase.open(WasmDatabase(sqlite3: sqlite, path: ':memory:'));
}

Future<WasmSqlite3> _load() async {
  final sqlite = await WasmSqlite3.loadFromUrlString(_wasmUrl.toDart);
  sqlite.registerVirtualFileSystem(InMemoryFileSystem(), makeDefault: true);
  return sqlite;
}
