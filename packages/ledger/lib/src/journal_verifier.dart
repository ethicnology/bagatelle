import 'dart:typed_data';

import 'package:primitives/primitives.dart';

import 'ledger_op.dart';

typedef JournalCore = (OpId, Uint8List, String);

List<SignedLedgerOp> verifyJournalCores(List<JournalCore> rows) => [
  for (final (id, bytes, signature) in rows)
    LedgerOpCodec.decode(bytes, declaredOpId: id, signatureHex: signature),
];

Future<List<SignedLedgerOp>> verifyJournalBatch(List<JournalCore> rows) async =>
    verifyJournalCores(rows);
