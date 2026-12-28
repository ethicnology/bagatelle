import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart';
import 'package:primitives/primitives.dart';

Widget _harness(Widget child, {BitcoinUnit bitcoinUnit = BitcoinUnit.sats}) =>
    WidgetsApp(
      color: const Color(0xFF000000),
      builder: (context, _) => MediaQuery(
        data: const MediaQueryData(size: Size(390, 844)),
        child: KitTheme(bitcoinUnit: bitcoinUnit, child: child),
      ),
    );

void main() {
  testWidgets(
    'KitFormattedAmount and KitPocketLabel follow KitTheme.bitcoinUnit',
    (tester) async {
      final amount = KitAmount(BigInt.from(2300), KitPocket.sats);

      await tester.pumpWidget(
        _harness(
          Column(
            children: [
              const KitPocketLabel(KitPocket.sats),
              KitFormattedAmount(amount: amount),
            ],
          ),
          bitcoinUnit: BitcoinUnit.sats,
        ),
      );

      expect(find.byType(KitSatoshiGlyph), findsNWidgets(2));
      expect(find.byType(KitBitcoinGlyph), findsNothing);
      expect(
        tester.getSemantics(find.byType(KitFormattedAmount)).label,
        'sats\n2 300 sats',
      );

      await tester.pumpWidget(
        _harness(
          Column(
            children: [
              const KitPocketLabel(KitPocket.sats),
              KitFormattedAmount(amount: amount),
            ],
          ),
          bitcoinUnit: BitcoinUnit.btc,
        ),
      );

      expect(find.byType(KitBitcoinGlyph), findsNWidgets(2));
      expect(find.byType(KitSatoshiGlyph), findsNothing);
      expect(
        tester.getSemantics(find.byType(KitFormattedAmount)).label,
        'BTC\n0,00002300 BTC',
      );
    },
  );

  testWidgets(
    'Pocket selection and Bitcoin unit changes are separate controls',
    (tester) async {
      var active = KitPocket.eur;
      var toggles = 0;

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => _harness(
            Column(
              children: [
                KitPocketSelector(
                  pockets: const [KitPocket.eur, KitPocket.sats],
                  active: active,
                  onChanged: (pocket) => setState(() => active = pocket),
                  segmentLabels: (pocket) =>
                      (title: pocket.code, destination: pocket.code),
                ),
                if (active == KitPocket.sats)
                  KitPersonalBalance(
                    eyebrow: 'Ton solde',
                    balance: KitAmount(BigInt.from(2300), KitPocket.sats),
                    onTapBalance: () => toggles++,
                  ),
              ],
            ),
          ),
        ),
      );

      await tester.tap(find.bySemanticsLabel(KitPocket.sats.code));
      await tester.pump();
      expect(active, KitPocket.sats);
      expect(toggles, 0);

      await tester.tap(find.bySemanticsLabel(KitPocket.sats.code));
      await tester.pump();
      expect(toggles, 0);
      await tester.tap(find.bySemanticsLabel(RegExp(r'Basculer en BTC')));
      await tester.pump();
      expect(active, KitPocket.sats);
      expect(toggles, 1);
    },
  );

  testWidgets(
    'KitKineticKeypadSheet switches bottom-left key between 000 and ,',
    (tester) async {
      final title = TextEditingController();
      addTearDown(title.dispose);

      await tester.pumpWidget(
        _harness(
          KitKineticKeypadSheet(
            amount: const KitAmount.draft('2300', KitPocket.sats),
            titleController: title,
            kind: ExpenseKind.expense,
            onKindChanged: (_) {},
            onDigitsChanged: (_) {},
            onDismiss: () {},
          ),
          bitcoinUnit: BitcoinUnit.sats,
        ),
      );

      expect(find.text('000'), findsOneWidget);
      expect(find.text(','), findsNothing);

      await tester.pumpWidget(
        _harness(
          KitKineticKeypadSheet(
            amount: const KitAmount.draft('0,000023', KitPocket.sats),
            titleController: title,
            kind: ExpenseKind.expense,
            onKindChanged: (_) {},
            onDigitsChanged: (_) {},
            onDismiss: () {},
          ),
          bitcoinUnit: BitcoinUnit.btc,
        ),
      );

      expect(find.text(','), findsOneWidget);
      expect(find.text('000'), findsNothing);
    },
  );
}
