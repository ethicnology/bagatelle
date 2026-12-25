import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart';
import 'package:primitives/primitives.dart';

import 'fixtures.dart';

void main() {
  test(
    'Weighted geometry caps without redistribution and handles empty splits',
    () {
      expect(
        KitParticipantTotemChip.visualHeight(
          count: 4,
          weight: 2,
          totalWeight: 5,
        ),
        44.8,
      );
      expect(
        KitParticipantTotemChip.visualHeight(
          count: 4,
          weight: 10,
          totalWeight: 10,
        ),
        88,
      );
      expect(
        KitParticipantTotemChip.visualHeight(
          count: 4,
          weight: 0,
          totalWeight: 0,
        ),
        0,
      );
    },
  );

  testWidgets(
    'Entry updates controlled digits, kind and split through intents',
    (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      var kind = ExpenseKind.expense;
      var raw = '';
      var weight = 1;
      var dismissed = 0;
      var pasted = 0;
      await pumpKit(
        tester,
        StatefulBuilder(
          builder: (context, setState) => KitKineticKeypadSheet(
            amount: KitAmount.draft(raw, KitPocket.eur),
            titleController: controller,
            kind: kind,
            onKindChanged: (value) => setState(() => kind = value),
            onDigitsChanged: (value) => setState(() => raw = value),
            onDismiss: () => dismissed++,
            onPasteBolt11: () => pasted++,
            participants: [
              KitSplitParticipant(
                id: MemberId('m0'),
                name: 'Camille',
                weight: weight,
              ),
            ],
            onWeightChanged: (_, value) => setState(() => weight = value),
            onResetWeights: () => setState(() => weight = 1),
            onSubmit: () {},
          ),
        ),
      );
      Future<void> tap(String label) async {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      for (final label in ['4', ',', '5', '0', '7']) {
        await tap(label);
      }
      expect(raw, '4,50');
      await tap('⌫');
      expect(raw, '4,5');
      expect(find.text('×'), findsOneWidget);
      final grabber = find.descendant(
        of: find.byType(KitSheetHeader),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is SizedBox && widget.width == 36 && widget.height == 4,
        ),
      );
      expect(grabber, findsOneWidget);
      expect(tester.getSize(grabber), const Size(36, 4));
      expect(find.bySemanticsLabel('Fermer'), findsOneWidget);
      expect(find.text('Coller BOLT11'), findsNothing);
      await tap('Payé par toi · Pour tous ›');
      expect(find.text('Options & Répartition'), findsOneWidget);
      expect(find.text('‹'), findsOneWidget);
      expect(find.bySemanticsLabel('Retour'), findsOneWidget);
      await tap('Coller BOLT11');
      expect(pasted, 1);
      await tap('1×');
      expect(weight, 2);
      await tap('Camille');
      expect(weight, 0);
      expect(find.text('Personne ne partage'), findsOneWidget);
      await tap('Tous');
      expect(weight, 1);
      await tap('‹');
      expect(find.text('×'), findsOneWidget);
      expect(find.text('4').hitTestable(), findsOneWidget);
      await tap('Nouvelle dépense ▾');
      await tap('Avance à un ami');
      expect(kind, ExpenseKind.advance);
      expect(find.text('Camille'), findsNothing);
      expect(find.text('À qui ? ›'), findsOneWidget);
      await tester.drag(
        find.byKey(const ValueKey('kit-entry-navigation')),
        const Offset(0, 120),
      );
      await tester.pumpAndSettle();
      expect(dismissed, 1);
    },
  );

  for (final pocket in [
    KitPocket.sats,
    const KitPocket(code: 'JPY', symbol: '¥', spokenUnit: 'yens', decimals: 0),
  ]) {
    testWidgets('${pocket.code} keypad does not offer a decimal key', (
      tester,
    ) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await pumpKit(
        tester,
        sampleEntry(controller, amount: KitAmount.draft('123', pocket)),
      );
      expect(find.text(','), findsNothing);
      expect(find.text('000'), findsOneWidget);
    });
  }
}
