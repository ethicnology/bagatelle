// ignore_for_file: avoid_print

import 'cases.dart';

Future<void> main() async {
  for (final (name, run) in syncCases) {
    await run();
    print('PASS $name');
  }
  print('${syncCases.length} tests passed');
}
