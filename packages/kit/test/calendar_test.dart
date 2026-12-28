import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart';

import 'fixtures.dart';

void main() {
  testWidgets('a narrow calendar keeps seven 48dp columns reachable', (
    tester,
  ) async {
    final selected = <DateTime>[];
    await pumpKit(
      tester,
      KitCalendarPickerSheet(
        initialDate: DateTime(2026, 6, 1),
        today: DateTime(2026, 6, 13),
        onSelect: selected.add,
        onDismiss: () {},
      ),
      size: const Size(320, 640),
    );
    final sunday = find.byWidgetPredicate(
      (widget) =>
          widget is Semantics && widget.properties.label == '7 juin 2026',
    );
    final days = find.byWidgetPredicate(
      (widget) =>
          widget is SingleChildScrollView &&
          widget.scrollDirection == Axis.horizontal,
    );
    expect(find.text('1er'), findsOneWidget);
    expect(
      find.textContaining('Fais défiler pour voir tous les jours'),
      findsOneWidget,
    );
    expect(sunday.hitTestable(), findsNothing);
    await tester.drag(days, const Offset(-80, 0));
    await tester.pumpAndSettle();
    expect(tester.getSize(sunday).width, 48);
    expect(tester.getSize(sunday).height, 48);
    await tester.tap(sunday);
    expect(selected, [DateTime(2026, 6, 7)]);
  });

  test('full dates use the month form used in sentences', () {
    expect(
      const KitStrings.fr().formatCalendarDayLabel(13, 6, 2026),
      '13 juin 2026',
    );
    expect(
      const KitStrings.fr().formatCalendarDayLabel(1, 6, 2026),
      '1er juin 2026',
    );
    expect(
      const KitStrings.en().formatCalendarDayLabel(13, 6, 2026),
      'June 13, 2026',
    );
    expect(
      const KitStrings.es().formatCalendarDayLabel(13, 6, 2026),
      '13 de junio de 2026',
    );
    expect(
      const KitStrings.ru().formatCalendarDayLabel(13, 6, 2026),
      '13 июня 2026 г.',
    );
    expect(
      const KitStrings.uk().formatCalendarDayLabel(13, 6, 2026),
      '13 червня 2026 р.',
    );
    expect(
      const KitStrings.hy().formatCalendarDayLabel(13, 6, 2026),
      '2026 թ. հունիսի 13',
    );
  });

  testWidgets(
    'KitCalendarPickerSheet navigates months, clamps > today, and selects days',
    (tester) async {
      final selected = <DateTime>[];
      final today = DateTime(2026, 5, 15);

      await pumpKit(
        tester,
        KitCalendarPickerSheet(
          initialDate: DateTime(2026, 5, 10),
          today: today,
          onSelect: selected.add,
          onDismiss: () {},
        ),
      );

      expect(find.text('Mai 2026'), findsOneWidget);
      expect(find.text('Aujourd’hui'), findsOneWidget);
      expect(find.text('Hier'), findsOneWidget);

      // Future day (16) is clamped and does not fire onSelect.
      await tester.tap(find.text('16'));
      await tester.pump();
      expect(selected, isEmpty);

      // Next month button is disabled when already on today's month.
      await tester.tap(find.bySemanticsLabel('Mois suivant'));
      await tester.pump();
      expect(find.text('Mai 2026'), findsOneWidget);

      // Navigate to previous month.
      await tester.tap(find.bySemanticsLabel('Mois précédent'));
      await tester.pump();
      expect(find.text('Avril 2026'), findsOneWidget);

      // Navigate back to current month.
      await tester.tap(find.bySemanticsLabel('Mois suivant'));
      await tester.pump();
      expect(find.text('Mai 2026'), findsOneWidget);

      // Select a valid past day.
      await tester.tap(find.text('12'));
      await tester.pump();
      expect(selected, [DateTime(2026, 5, 12)]);

      // Quick pill Hier selects May 14.
      await tester.tap(find.text('Hier'));
      await tester.pump();
      expect(selected.last, DateTime(2026, 5, 14));
    },
  );

  testWidgets('KitCalendarPickerSheet renders in both OLED and Paper themes', (
    tester,
  ) async {
    for (final brightness in KitBrightness.values) {
      await pumpKit(
        tester,
        KitCalendarPickerSheet(
          initialDate: DateTime(2026, 5, 15),
          today: DateTime(2026, 5, 15),
          onSelect: (_) {},
          onDismiss: () {},
        ),
        brightness: brightness,
      );
      expect(find.text('Mai 2026'), findsOneWidget);
      final colored = tester.widget<ColoredBox>(
        find
            .descendant(
              of: find.byType(KitCalendarPickerSheet),
              matching: find.byType(ColoredBox),
            )
            .first,
      );
      expect(colored.color, KitColors(brightness).field);
    }
  });

  testWidgets(
    'KitSettlementRecordSheet blocks overpayment until confirmation toggle is checked',
    (tester) async {
      final records = <KitEvidenceInput?>[];
      var confirmed = false;

      await pumpKit(
        tester,
        StatefulBuilder(
          builder: (context, setState) => KitSettlementRecordSheet(
            transfer: 'Sam → Alex',
            amount: euro(1500),
            overpayment: KitAmount(
              BigInt.from(500),
              KitPocket.eur,
              signed: true,
            ),
            overpaymentConfirmed: confirmed,
            onOverpaymentConfirmedChanged: (value) =>
                setState(() => confirmed = value),
            canRecord: confirmed,
            onDismiss: () {},
            onRecord: records.add,
          ),
        ),
      );

      expect(
        find.text(
          'Sur-paiement de +5,00\u00A0€ (inversera la dette)',
          findRichText: true,
        ),
        findsOneWidget,
      );

      // Blocked before confirming.
      await tester.tap(find.text("J'ai réglé").last);
      await tester.pump();
      expect(records, isEmpty);
      expect(
        find.text('Confirme le sur-paiement avant d’enregistrer.'),
        findsOneWidget,
      );

      // Check confirmation toggle, then submit succeeds.
      await tester.tap(find.text('Confirmer ce sur-paiement'));
      await tester.pump();
      expect(confirmed, isTrue);

      await tester.tap(find.text("J'ai réglé").last);
      await tester.pump();
      expect(records, hasLength(1));
    },
  );
}
