import 'package:bagatelle/src/invite_link.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart';

void main() {
  test(
    'routes compact fragments and hands unknown versions to the join error',
    () {
      for (final fragment in [
        'bagatelle=v2.example',
        'bagatelle=v9.example',
        '/join/v2.example',
      ]) {
        expect(
          inviteFragmentFromLink('https://example.invalid/#$fragment'),
          '#$fragment',
        );
      }
    },
  );

  test('native and public HTTP use a domainless, shareable invite', () {
    for (final location in [null, Uri.parse('http://public.example/')]) {
      final base = resolveInviteBase(
        configuredWebOrigin: '',
        webLocation: location,
      );
      final link = base.replace(fragment: 'bagatelle=v1.example');
      expect(link.toString(), 'bagatelle://invite#bagatelle=v1.example');
      expect(KitGroupInvite(link).link, link);
      expect(inviteFragmentFromLink(link.toString()), '#bagatelle=v1.example');
    }
    expect(
      () => KitGroupInvite(Uri.parse('bagatelle://other#bagatelle=v1.example')),
      throwsFormatException,
    );
  });

  test('web uses the deployment URL without copying query or hash data', () {
    for (final origin in ['https://split.example', 'http://100.64.0.6:18765']) {
      final uri = resolveInviteBase(
        configuredWebOrigin: '',
        webLocation: Uri.parse('$origin/app/?campaign=private#old'),
      );
      expect(uri.toString(), '$origin/app/');
    }
  });

  test('a configured origin takes precedence and fails closed if invalid', () {
    final webLocation = Uri.parse('https://current.example/');
    expect(
      resolveInviteBase(
        configuredWebOrigin: 'https://owned.example',
        webLocation: webLocation,
      ),
      Uri.parse('https://owned.example/'),
    );
    for (final origin in [
      'http://127.0.0.1',
      'https:/no-host',
      'https://user@owned.example/',
      'https://owned.example/#old',
      'https://owned.example/path',
      'https://owned.example/?query',
    ]) {
      expect(
        () => resolveInviteBase(
          configuredWebOrigin: origin,
          webLocation: webLocation,
        ),
        throwsFormatException,
      );
    }
  });
}
