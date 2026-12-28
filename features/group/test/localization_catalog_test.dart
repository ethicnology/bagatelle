import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group/group.dart';
import 'package:kit/kit.dart';

void main() {
  test('names and amounts do not take a suffix in ru, uk or hy', () {
    final root = [
      'lib/src/l10n',
      'features/group/lib/src/l10n',
    ].map(Directory.new).firstWhere((directory) => directory.existsSync());
    final suffix = RegExp(
      r'\{(?:name|amount|payer|payee|currency|fiat|bitcoin|from|to)\}'
      r'[\p{Pd}\p{L}ʼ’]*\p{L}',
      unicode: true,
    );
    for (final code in ['ru', 'uk', 'hy']) {
      final entries = jsonDecode(
        File('${root.path}/app_$code.arb').readAsStringSync(),
      ) as Map<String, dynamic>;
      for (final entry in entries.entries) {
        if (entry.value case final String message) {
          expect(
            suffix.hasMatch(message),
            isFalse,
            reason: '$code:${entry.key}',
          );
        }
      }
    }
  });

  for (final locale in BagatelleLocalizations.supportedLocales) {
    testWidgets('repayment actions at 320 dp / 2× (${locale.languageCode})', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final strings = await BagatelleLocalizations.delegate.load(locale);
      final labels = [
        strings.retryPrivateRepaymentReference,
        strings.joinRequestResend,
        strings.recreateWithProof,
        strings.pendingRepaymentCheckAgain,
      ];
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 640),
              textScaler: TextScaler.linear(2),
            ),
            child: KitTheme(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final label in labels)
                    KitTextControl(label, onTap: () {}),
                ],
              ),
            ),
          ),
        ),
      );
      for (final label in labels) {
        final action = find.widgetWithText(KitTextControl, label);
        expect(action.hitTestable(), findsOneWidget);
        final area = tester.getRect(action);
        expect(area.left, greaterThanOrEqualTo(0));
        expect(area.right, lessThanOrEqualTo(320));
      }
      expect(tester.takeException(), isNull);
    });
  }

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
