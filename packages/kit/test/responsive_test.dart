import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart';
import 'package:primitives/primitives.dart';

import 'fixtures.dart';

void main() {
  for (final (size, detent) in [
    (const Size(360, 780), 1.0),
    (const Size(360, 780), .92),
    (const Size(390, 844), 1.0),
    (const Size(390, 844), .92),
  ]) {
    testWidgets('All three entry chunks fit at $size ($detent)', (
      tester,
    ) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      final height = (size.height * detent).roundToDouble();
      await pumpKit(
        tester,
        Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(
            height: height,
            child: sampleEntry(
              controller,
              amount: const KitAmount.draft('123456789012,90', KitPocket.eur),
            ),
          ),
        ),
        size: size,
      );
      expect(tester.takeException(), isNull);
      final verticalScrollable = find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable &&
            axisDirectionToAxis(widget.axisDirection) == Axis.vertical,
      );
      expect(verticalScrollable, findsOneWidget);
      final scrollableWidget = tester.widget<Scrollable>(verticalScrollable);
      expect(scrollableWidget.physics, isA<NeverScrollableScrollPhysics>());
      expect(
        tester
            .state<ScrollableState>(verticalScrollable)
            .position
            .maxScrollExtent,
        0,
      );
      for (final chunk in ['navigation', 'amount', 'keypad']) {
        final rect = tester.getRect(find.byKey(ValueKey('kit-entry-$chunk')));
        expect(rect.top, greaterThanOrEqualTo(size.height - height));
        expect(rect.bottom, lessThanOrEqualTo(size.height));
      }
      expect(find.text('Ajouter').hitTestable(), findsOneWidget);
      expect(
        tester
            .getSize(find.byKey(const ValueKey('kit-entry-shortcuts')))
            .height,
        48,
      );
      final keypad = find.byKey(const ValueKey('kit-entry-keypad'));
      expect(
        find.descendant(
          of: keypad,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is DecoratedBox &&
                widget.decoration is BoxDecoration &&
                (widget.decoration as BoxDecoration).border != null,
          ),
        ),
        findsNothing,
      );
    });
  }

  for (final (height, scale, keyboard) in [
    (639.0, 1.0, 0.0),
    (780.0, 1.3, 0.0),
    (780.0, 1.0, 330.0),
  ]) {
    testWidgets(
      'Entry allows scrolling at height $height, scale $scale, inset $keyboard',
      (tester) async {
        final controller = TextEditingController();
        addTearDown(controller.dispose);
        await pumpKit(
          tester,
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(scale),
                viewInsets: EdgeInsets.only(bottom: keyboard),
              ),
              child: sampleEntry(controller),
            ),
          ),
          size: Size(360, height),
        );
        expect(find.byType(SingleChildScrollView), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final (count, expectedWidth) in [
    (1, 68.0),
    (2, 68.0),
    (3, 68.0),
    (4, 56.0),
    (5, 44.0),
    (6, 36.0),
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
      final horizon = tester.getRect(
        find.byKey(const ValueKey('kit-zero-horizon')),
      );
      expect(horizon.height, 2);
      var paintedBarArea = 0.0;
      for (final item in items) {
        final bar = tester.getRect(
          find.byKey(ValueKey('kit-totem-bar-${item.id}')),
        );
        expect(bar.width, expectedWidth);
        if (item.extent > 0) {
          expect(bar.bottom, horizon.top);
        } else {
          expect(bar.top, horizon.bottom);
        }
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

  testWidgets('Long sculpture discloses remaining balances without new bars', (
    tester,
  ) async {
    final items = sampleBalances(9);
    await pumpKit(
      tester,
      Center(
        child: KitTotemSculpture(balances: items, onExplain: (_) {}),
      ),
      size: const Size(320, 640),
    );
    final last = find.byKey(const ValueKey('kit-totem-bar-m8'));
    final bars = find.byWidgetPredicate(
      (widget) => '${widget.key}'.contains('kit-totem-bar-'),
    );
    expect(bars, findsNWidgets(6));
    expect(last, findsNothing);
    await tester.tap(find.text('+ 3 autres'));
    await tester.pumpAndSettle();
    expect(find.text('Sacha'), findsOneWidget);
    expect(bars, findsNWidgets(6));
  });

  testWidgets('A nonzero viewer stays visible ahead of larger balances', (
    tester,
  ) async {
    final items = sampleBalances(9);
    await pumpKit(
      tester,
      Center(
        child: KitTotemSculpture(
          balances: items,
          viewerId: items.last.id,
          onExplain: (_) {},
        ),
      ),
      size: const Size(320, 640),
    );
    expect(find.byKey(const ValueKey('kit-totem-bar-m8')), findsOneWidget);
    expect(find.byKey(const ValueKey('kit-totem-bar-m5')), findsNothing);
    expect(find.text('+ 3 autres'), findsOneWidget);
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

  testWidgets(
    'A settled participant keeps a neutral axis marker in columns and rows',
    (tester) async {
      final items = [
        KitTotemBalance(
          id: MemberId('m0'),
          name: 'Toi',
          initials: 'C',
          amount: euro(100, signed: true),
          extent: 1,
        ),
        KitTotemBalance(
          id: MemberId('m1'),
          name: 'Jules',
          initials: 'J',
          amount: euro(0),
          extent: 0,
        ),
        KitTotemBalance(
          id: MemberId('m2'),
          name: 'Nadia',
          initials: 'N',
          amount: euro(-100, signed: true),
          extent: -1,
        ),
        KitTotemBalance(
          id: MemberId('m3'),
          name: 'Théo',
          initials: 'T',
          amount: euro(0),
          extent: 0,
        ),
      ];
      for (final scale in [1.0, 2.0]) {
        await pumpKit(
          tester,
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: Center(
                child: KitTotemSculpture(
                  balances: items,
                  compact: true,
                  onExplain: (_) {},
                ),
              ),
            ),
          ),
          size: const Size(390, 844),
        );
        expect(
          find.byKey(const ValueKey('kit-zero-horizon')),
          scale == 1 ? findsOneWidget : findsNothing,
        );
        expect(find.byKey(const ValueKey('kit-totem-zero-m1')), findsOneWidget);
        expect(find.byKey(const ValueKey('kit-totem-bar-m1')), findsNothing);
        expect(find.text('Jules'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );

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
      expect(find.text('Lisbonne'), findsOneWidget);
      expect(find.byType(KitMoreIcon), findsOneWidget);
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
          tester.getCenter(find.byKey(balancesKey)).dx,
          lessThan(tester.getCenter(find.byKey(expensesKey)).dx),
        );
        expect(
          tester.getCenter(find.text('+ Nouvelle dépense')).dx,
          greaterThan(tester.getCenter(find.byKey(balancesKey)).dx),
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
