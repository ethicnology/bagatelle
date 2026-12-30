import 'dart:io';
import 'dart:isolate';

import 'journal_verifier.dart' show JournalCore, verifyJournalCores;
import 'ledger_op.dart';

export 'journal_verifier.dart' show JournalCore;

Future<void> _pending = Future.value();

Future<List<SignedLedgerOp>> verifyJournalBatch(List<JournalCore> rows) {
  final result = _pending.then((_) => _verify(rows));
  _pending = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
  return result;
}

Future<List<SignedLedgerOp>> _verify(List<JournalCore> rows) async {
  // Keep one CPU lane free on small phones, and cap Dart's allocation-heavy
  // signature verification at two workers across concurrent journal reads.
  if (rows.length < 16 || Platform.numberOfProcessors < 3) {
    return _worker(rows);
  }
  final middle = rows.length ~/ 2;
  final parts = await Future.wait([
    _worker(rows.sublist(0, middle)),
    _worker(rows.sublist(middle)),
  ]);
  return [...parts[0], ...parts[1]];
}

Future<List<SignedLedgerOp>> _worker(List<JournalCore> rows) =>
    Isolate.run(() => verifyJournalCores(rows));
