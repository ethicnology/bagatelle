import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart';

import 'fixtures.dart';

void main() {
  for (final (locale, names) in [
    (
      'en',
      ['Swiss francs', 'British pounds', 'Costa Rican colones', 'Japanese yen'],
    ),
    (
      'fr',
      [
        'francs suisses',
        'livres sterling',
        'colóns costariciens',
        'yens japonais',
      ],
    ),
    (
      'es',
      [
        'francos suizos',
        'libras esterlinas',
        'colones costarricenses',
        'yenes japoneses',
      ],
    ),
    (
      'ru',
      [
        'швейцарские франки',
        'фунты стерлингов',
        'коста-риканские колоны',
        'японские иены',
      ],
    ),
    (
      'uk',
      [
        'швейцарські франки',
        'фунти стерлінгів',
        'костариканські колони',
        'японські єни',
      ],
    ),
    (
      'hy',
      [
        'շվեյցարական ֆրանկ',
        'բրիտանական ֆունտ ստեռլինգ',
        'կոստառիկական կոլոն',
        'ճապոնական իեն',
      ],
    ),
  ]) {
    testWidgets(
      'speaks the localized names of four fiat currencies in $locale',
      (tester) async {
        const codes = ['CHF', 'GBP', 'CRC', 'JPY'];
        await pumpKit(
          tester,
          Center(
            child: KitTheme(
              strings: KitStrings.ofLocale(locale),
              child: Column(
                children: [
                  for (final code in codes)
                    KitFormattedAmount(
                      amount: KitAmount(
                        BigInt.two,
                        KitPocket(
                          code: code,
                          symbol: code,
                          spokenUnit: code,
                          decimals: 0,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
        for (final name in names) {
          expect(
            find.byWidgetPredicate(
              (widget) =>
                  widget is Semantics && widget.properties.label == '2 $name',
            ),
            findsOneWidget,
          );
        }
      },
    );
  }

  for (final (locale, unit) in [
    ('fr', 'euros'),
    ('ru', 'евро'),
    ('uk', 'євро'),
    ('hy', 'եվրո'),
  ]) {
    testWidgets('uses localized spoken euros in $locale', (tester) async {
      await pumpKit(
        tester,
        Center(
          child: KitTheme(
            strings: KitStrings.ofLocale(locale),
            child: KitFormattedAmount(amount: euro(120)),
          ),
        ),
      );
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Semantics && widget.properties.label == '1,20 $unit',
        ),
        findsOneWidget,
      );
    });
  }
}
