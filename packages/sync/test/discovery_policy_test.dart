@TestOn('vm')
library;

import 'dart:io';

import 'package:test/test.dart';

void main() {
  test('all incoming discovery tags use the backend HMAC verifier', () {
    // Behavioral tests can detect acceptance of a wrong tag, but cannot
    // distinguish secure verification from equality without unreliable timing.
    final path = Platform.script.resolve('../lib/src/group_sync_engine.dart');
    final packageFile = File.fromUri(path);
    final source =
        (packageFile.existsSync()
                ? packageFile
                : File('lib/src/group_sync_engine.dart').existsSync()
                ? File('lib/src/group_sync_engine.dart')
                : File('packages/sync/lib/src/group_sync_engine.dart'))
            .readAsStringSync();
    expect(RegExp(r"\.tag\('t'\)").allMatches(source), hasLength(1));
    expect(source, contains('await _keys.verifyDiscoveryTag('));
    expect(
      RegExp(r'await _verifyDiscoveryTag\(event\)').allMatches(source),
      hasLength(3),
    );
  });
}
