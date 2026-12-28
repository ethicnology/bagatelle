import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart';
import 'package:primitives/primitives.dart';

import 'fixtures.dart';

void main() {
  testWidgets('adding a zero amount explains what to enter', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    var submissions = 0;
    await pumpKit(
      tester,
      KitKineticKeypadSheet(
        amount: const KitAmount.draft('0,00', KitPocket.eur),
        titleController: controller,
        kind: ExpenseKind.expense,
        onKindChanged: (_) {},
        onDigitsChanged: (_) {},
        onDismiss: () {},
        onSubmit: () => submissions++,
      ),
    );
    await tester.tap(find.text('Ajouter'));
    await tester.pump();
    expect(find.text('Saisis un montant supérieur à zéro.'), findsOneWidget);
    expect(submissions, 0);
  });

  testWidgets('physical entry keys leave a focused description alone', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    var raw = '';
    var dismissed = 0;
    var submitted = 0;
    await pumpKit(
      tester,
      StatefulBuilder(
        builder: (_, setState) => KitKineticKeypadSheet(
          amount: KitAmount.draft(raw, KitPocket.eur),
          titleController: controller,
          kind: ExpenseKind.expense,
          onKindChanged: (_) {},
          onDigitsChanged: (digits) => setState(() => raw = digits),
          onDismiss: () => dismissed++,
          onSubmit: () => submitted++,
        ),
      ),
    );
    Future<void> key(LogicalKeyboardKey key, [String? char]) async {
      await tester.sendKeyDownEvent(key, character: char);
      await tester.sendKeyUpEvent(key);
      await tester.pumpAndSettle();
    }

    await key(LogicalKeyboardKey.digit4, '4');
    await key(LogicalKeyboardKey.period, '.');
    await key(LogicalKeyboardKey.digit2, '2');
    expect(raw, '4,2');
    await tester.tap(find.byType(KitTextInput));
    await tester.pumpAndSettle();
    expect(find.text('C’était quoi ?'), findsOneWidget);
    await key(LogicalKeyboardKey.digit8, '8');
    expect(raw, '4,2');
    await tester.tap(find.text('0'));
    await tester.pumpAndSettle();
    expect(raw, '4,20');
    await key(LogicalKeyboardKey.backspace);
    expect(raw, '4,2');
    await key(LogicalKeyboardKey.enter);
    expect(submitted, 1);
    await tester.tap(find.text('Nouvelle dépense'));
    await tester.pumpAndSettle();
    expect(find.text('Type de dépense'), findsOneWidget);
    await key(LogicalKeyboardKey.escape);
    expect(find.text('Type de dépense'), findsNothing);
    expect(dismissed, 0);
    await key(LogicalKeyboardKey.escape);
    expect(dismissed, 1);
  });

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
      await tester.tap(find.byType(KitBackspaceIcon));
      await tester.pumpAndSettle();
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
      expect(find.text('Coller une facture Lightning'), findsNothing);
      await tap('Payé par toi · Pour tous ›');
      expect(find.text('Options & Répartition'), findsOneWidget);
      expect(find.text('‹'), findsOneWidget);
      expect(find.bySemanticsLabel('Retour'), findsOneWidget);
      await tap('Coller une facture Lightning');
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
      await tap('Nouvelle dépense');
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

  testWidgets(
    'description EditableTextState and IME survive Android viewInsets change',
    (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      var raw = '42';
      var inset = 0.0;
      late StateSetter updateInset;
      await pumpKit(
        tester,
        StatefulBuilder(
          builder: (context, setState) {
            updateInset = setState;
            final data = MediaQuery.of(context);
            return MediaQuery(
              data: data.copyWith(viewInsets: EdgeInsets.only(bottom: inset)),
              child: KitKineticKeypadSheet(
                amount: KitAmount.draft(raw, KitPocket.eur),
                titleController: controller,
                kind: ExpenseKind.expense,
                onKindChanged: (_) {},
                onDigitsChanged: (digits) => setState(() => raw = digits),
                onDismiss: () {},
              ),
            );
          },
        ),
      );

      final editableFinder = find.descendant(
        of: find.byType(KitTextInput),
        matching: find.byType(EditableText),
      );
      await tester.tap(find.byType(KitTextInput));
      await tester.pump();
      final stateBefore = tester.state<EditableTextState>(editableFinder);
      expect(tester.testTextInput.hasAnyClients, isTrue);
      expect(tester.testTextInput.isVisible, isTrue);

      updateInset(() => inset = 320);
      await tester.pump();
      final stateAfter = tester.state<EditableTextState>(editableFinder);
      expect(identical(stateBefore, stateAfter), isTrue);
      expect(tester.testTextInput.isVisible, isTrue);

      tester.testTextInput.enterText('Cafe');
      await tester.pump();
      expect(controller.text, 'Cafe');
      expect(raw, '42');
    },
  );
}
