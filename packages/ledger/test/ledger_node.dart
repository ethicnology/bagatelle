// ignore_for_file: avoid_print

import 'ledger_cases.dart';

void main() {
  var count = 0;
  ledgerCases((name, run) {
    run();
    count++;
    print('PASS $name');
  });
  print('$count ledger checks passed');
}
