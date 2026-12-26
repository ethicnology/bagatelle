import 'dart:isolate';

Future<T> runLedgerWork<T>(T Function() work) => Isolate.run(work);
