import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group/group.dart';
import 'package:kit/kit.dart';
import 'package:ledger/ledger.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';
import 'package:sync/sync.dart';

void main() {
  testWidgets(
    'percentage rows speak allocations and save basis points without accepting an invalid edit',
    (tester) async {
      final (workspace, group) = (await tester.runAsync(() async {
        final secrets = InMemorySecretsStore();
        final workspace = GroupWorkspace(
          ledger: MemoryLedgerStore(),
          secrets: secrets,
          keys: BagatelleKeyManager(secrets),
          syncStore: SyncStore.memory(),
          historicalQuote: (_, _) async => null,
          spotQuote: (_) async => null,
          inviteBase: Uri.https('bagatelle.app'),
        );
        final group = await workspace.create(
          title: 'Voyage',
          members: [(name: 'Camille', weight: 1), (name: 'Jules', weight: 1)],
          currency: Currency.eur,
          policy: AccountingPolicy.twoPocketFiatPreserved,
        );
        return (workspace, group);
      }))!;
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final semantics = tester.ensureSemantics();

      Future<void> tap(Finder finder) async {
        for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)),
          );
          await tester.pump(const Duration(milliseconds: 20));
        }
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.runAsync(() => tester.tap(finder));
        await tester.pumpAndSettle();
      }

      try {
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('fr'),
            localizationsDelegates:
                BagatelleLocalizations.localizationsDelegates,
            supportedLocales: BagatelleLocalizations.supportedLocales,
            home: KitTheme(
              brightness: KitBrightness.oled,
              child: GroupScreen(workspace: workspace, initialGroup: group),
            ),
          ),
        );
        await tap(find.text('+ Première dépense'));
        await tester.enterText(find.byType(EditableText).first, 'Pourcentages');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        for (final key in ['4', '2', ',', '5', '0']) {
          await tap(find.bySemanticsLabel(key == ',' ? 'Virgule' : key));
        }
        await tap(find.textContaining('Pour tous ›'));
        await tap(find.text('%'));
        final row = find.byKey(ValueKey('kit-split-row-${MemberId('m0')}'));
        final input = find.descendant(
          of: row,
          matching: find.byType(EditableText),
        );
        await tester.enterText(input, '100');
        await tester.pumpAndSettle();
        expect(find.text('Total : 100,00 %'), findsOneWidget);
        expect(
          find.descendant(
            of: row,
            matching: find.text('100 % · 42,50\u00A0€', findRichText: true),
          ),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(RegExp('100 pour cent, 42,50 euros')),
          findsWidgets,
        );
        final sheet = find.byType(KitKineticKeypadSheet);
        expect(tester.widget<KitKineticKeypadSheet>(sheet).submitError, isNull);
        await tester.enterText(input, '50');
        await tester.pumpAndSettle();
        expect(find.text('Total : 50,00 %'), findsOneWidget);
        expect(
          find.text('50 % · 21,25\u00A0€', findRichText: true),
          findsOneWidget,
        );
        expect(
          tester.widget<KitKineticKeypadSheet>(sheet).submitError,
          isNotNull,
        );

        final other = find.byKey(ValueKey('kit-split-row-${MemberId('m1')}'));
        await tester.enterText(
          find.descendant(of: other, matching: find.byType(EditableText)),
          '50',
        );
        await tester.pumpAndSettle();
        expect(find.text('Total : 100,00 %'), findsOneWidget);
        expect(
          find.text('50 % · 21,25\u00A0€', findRichText: true),
          findsNWidgets(2),
        );
        expect(tester.widget<KitKineticKeypadSheet>(sheet).submitError, isNull);
        await tap(find.text('Appliquer'));
        await tester.tap(find.text('Ajouter'));
        for (
          var frame = 0;
          frame < 100 && sheet.evaluate().isNotEmpty;
          frame++
        ) {
          await tester.pump(const Duration(milliseconds: 16));
          await tester.runAsync(
            () async => Future<void>.delayed(const Duration(milliseconds: 5)),
          );
        }
        expect(sheet, findsNothing);
        final saved = (await tester.runAsync(() => workspace.project(group)))!
            .expenses
            .single;
        expect(saved.expense.participants.map((part) => part.weight), [
          5000,
          5000,
        ]);
        await tap(find.text('Pourcentages'));
        await tap(find.text('Modifier'));
        await tap(find.textContaining('Pour tous ›'));
        await tester.enterText(input, '60');
        await tester.pumpAndSettle();
        final apply = find.widgetWithText(KitTextControl, 'Appliquer');
        expect(
          tester.widget<KitKineticKeypadSheet>(sheet).submitError,
          isNotNull,
        );
        await tap(apply);
        final submit = find.text('Enregistrer').hitTestable();
        if (submit.evaluate().isNotEmpty) await tap(submit);
        final after = (await tester.runAsync(() => workspace.project(group)))!
            .expenses
            .single;
        expect(after.effectiveOpId, saved.effectiveOpId);
        expect(after.expense.participants.map((part) => part.weight), [
          5000,
          5000,
        ]);
      } finally {
        semantics.dispose();
        await tester.pumpWidget(const SizedBox.shrink());
        var closed = false;
        final disposal = () async {
          await workspace.dispose();
          await workspace.ledger.close();
          await workspace.syncStore.close();
          workspace.secrets.close();
        }().whenComplete(() => closed = true);
        for (var i = 0; i < 100 && !closed; i++) {
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)),
          );
        }
        expect(closed, isTrue, reason: 'Workspace finishes closing');
        await disposal;
      }
    },
  );
}
