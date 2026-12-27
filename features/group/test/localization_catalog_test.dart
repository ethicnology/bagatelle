import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group/group.dart';

void main() {
  const systemLabel = {
    'en': 'System',
    'es': 'Sistema',
    'fr': 'Système',
    'hy': 'Համակարգ',
    'ru': 'Системный',
    'uk': 'Системна',
  };

  test(
    'all six catalogues provide their settings and framework labels',
    () async {
      expect(
        BagatelleLocalizations.supportedLocales.map(
          (locale) => locale.languageCode,
        ),
        unorderedEquals(systemLabel.keys),
      );
      for (final MapEntry(key: code, value: label) in systemLabel.entries) {
        final locale = Locale(code);
        final strings = await BagatelleLocalizations.delegate.load(locale);
        expect(strings.languageSystem, label, reason: code);
        for (final delegate in BagatelleLocalizations.localizationsDelegates) {
          expect(
            delegate.isSupported(locale),
            isTrue,
            reason: '$delegate: $code',
          );
        }
      }
    },
  );
}
