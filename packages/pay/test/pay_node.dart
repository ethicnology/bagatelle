// ignore_for_file: avoid_print

import 'pay_cases.dart';

void main() {
  var count = 0;
  payCases((name, run) {
    run();
    count++;
    print('PASS $name');
  });
  print('$count pay checks passed');
}
