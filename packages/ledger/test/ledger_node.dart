// ignore_for_file: avoid_print

import 'ledger_cases.dart';
import 'memory_ledger_store_cases.dart';

Future<void> main() async {
  var count = 0;
  ledgerCases((name, run) {
    run();
    count++;
    print('PASS $name');
  });
  final asyncCases = <(String, Future<void> Function())>[];
  memoryLedgerStoreCases((name, run) => asyncCases.add((name, run)));
  for (final (name, run) in asyncCases) {
    await run();
    count++;
    print('PASS $name');
  }
  print('$count ledger checks passed');
}
