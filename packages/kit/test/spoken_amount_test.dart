import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart';

import 'fixtures.dart';

void main() {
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
