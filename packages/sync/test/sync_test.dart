import 'package:test/test.dart';

import 'cases.dart';

void main() {
  for (final (name, run) in syncCases) {
    test(name, run, timeout: const Timeout(Duration(minutes: 2)));
  }
}
