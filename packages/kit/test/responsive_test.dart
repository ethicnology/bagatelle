import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart';

import 'fixtures.dart';

void main() {
  for (final size in [const Size(360, 780), const Size(390, 844)]) {
    testWidgets('All three entry chunks fit at $size', (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await pumpKit(
        tester,
        sampleEntry(
          controller,
          amount: const KitAmount.draft('123456789012,90', KitPocket.eur),
        ),
        size: size,
      );
      expect(tester.takeException(), isNull);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              axisDirectionToAxis(widget.axisDirection) == Axis.vertical,
        ),
        findsNothing,
      );
      for (final chunk in ['navigation', 'amount', 'keypad']) {
        final rect = tester.getRect(find.byKey(ValueKey('kit-entry-$chunk')));
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.bottom, lessThanOrEqualTo(size.height));
      }
      expect(find.text('Enregistrer').hitTestable(), findsOneWidget);
    });
  }

  for (final (count, expectedWidth) in [
    (2, 68.0),
    (3, 56.0),
    (4, 44.0),
    (5, 36.0),
  ]) {
    testWidgets('$count totems at 320dp use $expectedWidth dp bars', (
      tester,
    ) async {
      final items = sampleBalances(count);
      await pumpKit(
        tester,
        Center(
          child: KitTotemSculpture(balances: items, onExplain: (_) {}),
        ),
        size: const Size(320, 640),
      );
      var paintedBarArea = 0.0;
      for (final item in items) {
        final bar = tester.getSize(
          find.byKey(ValueKey('kit-totem-bar-${item.id}')),
        );
        expect(bar.width, expectedWidth);
        paintedBarArea += bar.width * bar.height;
        final hit = tester.getSize(
          find
              .bySemanticsLabel(
                '${item.name}, ${item.amount.spoken}. Pourquoi ce montant ?',
              )
              .first,
        );
        expect(hit.width, greaterThanOrEqualTo(48));
        expect(hit.height, greaterThanOrEqualTo(48));
      }
      expect(
        paintedBarArea / (320 * KitTotemSculpture.stageHeight),
        lessThanOrEqualTo(.50),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Long sculpture scrolls to every individual', (tester) async {
    final items = sampleBalances(9);
    await pumpKit(
      tester,
      Center(
        child: KitTotemSculpture(balances: items, onExplain: (_) {}),
      ),
      size: const Size(320, 640),
    );
    final last = find.byKey(const ValueKey('kit-totem-bar-m8'));
    expect(last.hitTestable(), findsNothing);
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(-260, 0),
    );
    await tester.pumpAndSettle();
    expect(last.hitTestable(), findsOneWidget);
  });

  testWidgets('Empty, settled and unresolved horizons stay distinct', (
    tester,
  ) async {
    for (final (empty, provisional, pending, label) in [
      (true, false, false, 'Rien à régler'),
      (false, false, false, 'On est quittes.'),
      (false, true, true, 'Soldes provisoires'),
    ]) {
      await pumpKit(
        tester,
        Center(
          child: KitTotemSculpture(
            balances: const [],
            emptyGroup: empty,
            provisional: provisional,
            awaitingConfirmation: pending,
            onExplain: (_) {},
          ),
        ),
      );
      expect(find.text(label), findsOneWidget);
      expect(
        find.text('Réception à confirmer'),
        pending ? findsOneWidget : findsNothing,
      );
    }
  });

  for (final (width, height, contentWidth, wide) in [
    (390.0, 844.0, 390.0, false),
    (599.0, 844.0, 599.0, false),
    (600.0, 900.0, 540.0, false),
    (700.0, 900.0, 540.0, false),
    (839.0, 900.0, 540.0, false),
    (840.0, 768.0, 960.0, true),
    (1024.0, 768.0, 960.0, true),
  ]) {
    testWidgets('Adaptive chrome at ${width.toInt()}dp', (tester) async {
      const expensesKey = ValueKey('expenses-pane');
      const balancesKey = ValueKey('balances-pane');
      await pumpKit(
        tester,
        AdaptiveScaffold(
          groupName: 'Lisbonne',
          expenses: const ColoredBox(
            key: expensesKey,
            color: Color(0xff000000),
          ),
          balances: const ColoredBox(
            key: balancesKey,
            color: Color(0xff000000),
          ),
          activeTab: KitTab.expenses,
          onTabChanged: (_) {},
          onAddExpense: () {},
        ),
        size: Size(width, height),
      );
      expect(find.text('Lisbonne ▾'), findsOneWidget);
      expect(find.text('···'), findsOneWidget);
      expect(find.byKey(expensesKey).hitTestable(), findsOneWidget);
      expect(
        find.byKey(balancesKey).hitTestable(),
        wide ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('+ Nouvelle dépense'),
        wide ? findsOneWidget : findsNothing,
      );
      expect(
        find.byType(KitBottomCommandBar),
        wide ? findsNothing : findsOneWidget,
      );
      if (wide) {
        expect(
          tester.getCenter(find.byKey(expensesKey)).dx,
          lessThan(tester.getCenter(find.byKey(balancesKey)).dx),
        );
      } else {
        expect(tester.getSize(find.byKey(expensesKey)).width, contentWidth);
        expect(tester.getSize(find.byType(KitBottomCommandBar)).height, 56);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Mobile switches retain independent scroll positions', (
    tester,
  ) async {
    var tab = KitTab.expenses;
    await pumpKit(
      tester,
      StatefulBuilder(
        builder: (context, setState) => AdaptiveScaffold(
          groupName: 'Lisbonne',
          expenses: ListView.builder(
            itemBuilder: (_, i) => Text('expense $i'),
            itemExtent: 60,
            itemCount: 50,
          ),
          balances: ListView.builder(
            itemBuilder: (_, i) => Text('balance $i'),
            itemExtent: 60,
            itemCount: 50,
          ),
          activeTab: tab,
          onTabChanged: (value) => setState(() => tab = value),
          onAddExpense: () {},
        ),
      ),
    );
    ScrollPosition position(String row) =>
        Scrollable.of(tester.element(find.text(row))).position;
    final expensePosition = position('expense 0');
    await tester.drag(find.text('expense 4'), const Offset(0, -310));
    await tester.pumpAndSettle();
    final expenseOffset = expensePosition.pixels;
    expect(expenseOffset, greaterThan(0));
    await tester.tap(find.text('Soldes'));
    await tester.pumpAndSettle();
    final balancePosition = position('balance 0');
    expect(balancePosition.pixels, 0);
    await tester.drag(find.text('balance 4'), const Offset(0, -130));
    await tester.pumpAndSettle();
    final balanceOffset = balancePosition.pixels;
    expect(balanceOffset, greaterThan(0));
    await tester.tap(find.text('Dépenses'));
    await tester.pumpAndSettle();
    expect(expensePosition.pixels, expenseOffset);
    expect(balancePosition.pixels, balanceOffset);
  });
}
