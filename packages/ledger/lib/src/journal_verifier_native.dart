import 'dart:isolate';

import 'journal_verifier.dart' show JournalCore, verifyJournalCores;
import 'ledger_op.dart';

export 'journal_verifier.dart' show JournalCore;

Future<List<SignedLedgerOp>> verifyJournalBatch(List<JournalCore> rows) =>
    rows.length < 8
    ? Future.sync(() => verifyJournalCores(rows))
    : Isolate.run(() => verifyJournalCores(rows));
