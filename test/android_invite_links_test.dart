import 'package:bagatelle/src/android_invite_links.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('org.ethicnology.bagatelle/deeplink');

  tearDown(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });

  test(
    'cold-start fragments and query parameters use the same format',
    () async {
      final pending = [
        'bagatelle://invite#bagatelle=v1.first',
        'bagatelle://invite?bagatelle=v1.second',
        'bagatelle://invite?bagatelle=v1.first&bagatelle=v1.second',
      ];
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        expect(call.method, 'consumeInitialLink');
        return pending.isEmpty ? null : pending.removeAt(0);
      });
      expect(await consumeInitialAndroidInvite(), '#bagatelle=v1.first');
      expect(await consumeInitialAndroidInvite(), '#bagatelle=v1.second');
      expect(await consumeInitialAndroidInvite(), isNull);
      expect(await consumeInitialAndroidInvite(), isNull);
    },
  );

  test('a platform error or missing plugin does not prevent startup', () async {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (_) async {
      throw PlatformException(code: 'unavailable');
    });
    expect(await consumeInitialAndroidInvite(), isNull);
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    expect(await consumeInitialAndroidInvite(), isNull);
  });
}
