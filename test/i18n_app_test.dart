import 'package:bagatelle/bootstrap.dart';
import 'package:bagatelle/navigation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart';
import 'package:primitives/primitives.dart';

Future<void> _awaitWidget(
  WidgetTester tester,
  Finder finder, {
  bool present = true,
}) async {
  for (var i = 0; i < 120; i++) {
    await tester.pump(const Duration(milliseconds: 45));
    if (finder.evaluate().isNotEmpty == present) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
  }
  expect(finder, present ? findsWidgets : findsNothing);
}

Future<void> _tap(
  WidgetTester tester,
  Finder finder, {
  bool settle = true,
}) async {
  await _awaitWidget(tester, finder);
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
  await tester.runAsync(() async => tester.tap(finder.first));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

Future<void> _close(WidgetTester tester, AppDependencies dependencies) async {
  var finished = false;
  final disposed = dependencies.dispose().whenComplete(() => finished = true);
  for (var i = 0; i < 100 && !finished; i++) {
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
  }
  await tester.runAsync(() => disposed);
}

typedef _LocaleSpec = ({
  String code,
  String createGroupButton,
  String groupNameExample,
  String yourFirstName,
  String createGroupSubmit,
  String expensesTab,
  String balancesTab,
  String decimalSeparator,
  String menuLabel,
  String settingsTitle,
  String languageRow,
  String firstExpense,
  String today,
});

const _locales = <_LocaleSpec>[
  (
    code: 'fr',
    createGroupButton: '+ Créer un groupe',
    groupNameExample: 'Par ex : Week-end Lyon',
    yourFirstName: 'Ton prénom',
    createGroupSubmit: 'Créer le groupe',
    expensesTab: 'Dépenses',
    balancesTab: 'Soldes',
    decimalSeparator: ',',
    menuLabel: 'Menu',
    settingsTitle: 'Réglages',
    languageRow: 'Langue',
    firstExpense: '+ Première dépense',
    today: 'Aujourd’hui',
  ),
  (
    code: 'es',
    createGroupButton: '+ Crear un grupo',
    groupNameExample: 'Por ejemplo: Fin de semana en Lyon',
    yourFirstName: 'Tu nombre',
    createGroupSubmit: 'Crear grupo',
    expensesTab: 'Gastos',
    balancesTab: 'Saldos',
    decimalSeparator: ',',
    menuLabel: 'Menú',
    settingsTitle: 'Ajustes',
    languageRow: 'Idioma',
    firstExpense: '+ Primer gasto',
    today: 'Hoy',
  ),
  (
    code: 'ru',
    createGroupButton: '+ Создать группу',
    groupNameExample: 'Например: Выходные в Лионе',
    yourFirstName: 'Ваше имя',
    createGroupSubmit: 'Создать группу',
    expensesTab: 'Расходы',
    balancesTab: 'Балансы',
    decimalSeparator: ',',
    menuLabel: 'Меню',
    settingsTitle: 'Настройки',
    languageRow: 'Язык',
    firstExpense: '+ Первый расход',
    today: 'Сегодня',
  ),
  (
    code: 'uk',
    createGroupButton: '+ Створити групу',
    groupNameExample: 'Наприклад: Вихідні в Ліоні',
    yourFirstName: 'Ваше ім’я',
    createGroupSubmit: 'Створити групу',
    expensesTab: 'Витрати',
    balancesTab: 'Баланси',
    decimalSeparator: ',',
    menuLabel: 'Меню',
    settingsTitle: 'Налаштування',
    languageRow: 'Мова',
    firstExpense: '+ Перша витрата',
    today: 'Сьогодні',
  ),
  (
    code: 'hy',
    createGroupButton: '+ Ստեղծել խումբ',
    groupNameExample: 'Օր.՝ Շաբաթավերջ Լիոնում',
    yourFirstName: 'Ձեր անունը',
    createGroupSubmit: 'Ստեղծել խումբը',
    expensesTab: 'Ծախսեր',
    balancesTab: 'Հաշվեկշիռ',
    decimalSeparator: ',',
    menuLabel: 'Մենյու',
    settingsTitle: 'Կարգավորումներ',
    languageRow: 'Լեզու',
    firstExpense: '+ Առաջին ծախսը',
    today: 'Այսօր',
  ),
  (
    code: 'en',
    createGroupButton: '+ Create a group',
    groupNameExample: 'E.g. Lyon weekend',
    yourFirstName: 'Your first name',
    createGroupSubmit: 'Create group',
    expensesTab: 'Expenses',
    balancesTab: 'Balances',
    decimalSeparator: '.',
    menuLabel: 'Menu',
    settingsTitle: 'Settings',
    languageRow: 'Language',
    firstExpense: '+ First expense',
    today: 'Today',
  ),
];

void main() {
  for (final spec in _locales) {
    testWidgets(
      'full app renders cleanly in ${spec.code} at 360x780 with zero overflows',
      (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final deps = await tester.runAsync(
          () => AppDependencies.open(inMemory: true),
        );
        try {
          await tester.pumpWidget(
            BagatelleApp(dependencies: deps, initialLocale: Locale(spec.code)),
          );
          await _awaitWidget(tester, find.text(spec.createGroupButton));
          await _tap(tester, find.text(spec.createGroupButton));

          Finder input(String label) => find.byWidgetPredicate(
            (widget) => widget is KitTextInput && widget.label == label,
          );
          await _awaitWidget(tester, input(spec.groupNameExample));
          await tester.enterText(input(spec.groupNameExample), 'Trip');
          await tester.enterText(input(spec.yourFirstName), 'Alex');
          await tester.pumpAndSettle();

          await _tap(tester, find.text(spec.createGroupSubmit), settle: false);
          await _awaitWidget(
            tester,
            input(spec.groupNameExample),
            present: false,
          );
          await _awaitWidget(tester, find.text(spec.expensesTab));
          expect(find.text(spec.balancesTab), findsOneWidget);

          final kitStrings = KitStrings.ofLocale(spec.code);
          await _tap(tester, find.bySemanticsLabel(spec.menuLabel));
          expect(find.text(spec.settingsTitle), findsWidgets);
          expect(find.text(spec.languageRow), findsOneWidget);
          await _tap(tester, find.bySemanticsLabel(kitStrings.back));
          expect(find.text(spec.settingsTitle), findsNothing);

          // Open Balances tab and back to Expenses
          await _tap(tester, find.text(spec.balancesTab));
          await _tap(tester, find.text(spec.expensesTab));

          // Open + New expense keypad and verify locale decimal separator
          await _tap(tester, find.text(spec.firstExpense));
          await _awaitWidget(tester, find.byType(KitKineticKeypadSheet));
          expect(find.text(spec.decimalSeparator), findsOneWidget);

          // Open Calendar picker sheet from keypad
          await _tap(tester, find.text(spec.today));
          await _awaitWidget(tester, find.byType(KitCalendarPickerSheet));
          await _tap(tester, find.bySemanticsLabel(kitStrings.back));
          expect(find.byType(KitCalendarPickerSheet), findsNothing);
          await _tap(tester, find.bySemanticsLabel(kitStrings.close).last);
          expect(find.byType(KitKineticKeypadSheet), findsNothing);

          expect(tester.takeException(), isNull);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await _close(tester, deps!);
        }
      },
    );
  }

  testWidgets('English BTC exact shares and settlement drafts use a point', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final deps = (await tester.runAsync(
      () => AppDependencies.open(inMemory: true),
    ))!;
    try {
      await tester.runAsync(() async {
        final group = await deps.workspace.create(
          title: 'Trip',
          members: const [(name: 'Alex', weight: 1), (name: 'Sam', weight: 1)],
          currency: Currency.eur,
          policy: AccountingPolicy.twoPocketFiatPreserved,
          startInSats: true,
        );
        await deps.workspace.activate(group);
      });
      await tester.pumpWidget(
        BagatelleApp(dependencies: deps, initialLocale: const Locale('en')),
      );
      const strings = KitStrings.en();
      await _tap(tester, find.bySemanticsLabel(strings.addExpenseLabel));
      final keypad = find.byType(KitKineticKeypadSheet);
      await tester.enterText(find.byType(EditableText).first, 'Coffee');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await _tap(
        tester,
        find.byKey(const ValueKey('kit-mobile-amount-control')),
      );
      await _tap(tester, find.descendant(of: keypad, matching: find.text('5')));
      await _tap(
        tester,
        find.descendant(of: keypad, matching: find.text('000')),
      );

      await _tap(tester, find.text('Finish entering amount'));
      Finder options() =>
          find.descendant(of: keypad, matching: find.text('For 2'));
      Finder shareField(String member) => find.descendant(
        of: find.byKey(ValueKey('kit-split-row-$member')),
        matching: find.byType(EditableText),
      );
      await _tap(tester, options());
      await _tap(tester, find.text('Amounts'));
      final alexShare = shareField('m0');
      final samShare = shareField('m1');
      expect(tester.widget<EditableText>(samShare).keyboardType.decimal, false);
      await tester.enterText(alexShare, '2700');
      await tester.enterText(samShare, '2300');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await _tap(tester, find.text('Apply'));
      await _tap(tester, find.bySemanticsLabel('Switch to BTC'));
      await _tap(tester, options());
      final btcShare = tester.widget<EditableText>(samShare);
      expect(btcShare.keyboardType.decimal, true);
      expect(btcShare.controller.text, '0.000023');
      expect(btcShare.controller.selection.end, lessThanOrEqualTo(8));
      expect(
        tester.widget<EditableText>(alexShare).controller.text,
        '0.000027',
      );
      await tester.enterText(samShare, '0.00002300');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await _tap(tester, find.text('Apply'));
      await _tap(tester, find.text('Add'), settle: false);
      await _awaitWidget(tester, keypad, present: false);
      await _awaitWidget(tester, find.text('Coffee'));

      await _tap(tester, find.text('Balances'));
      await _tap(tester, find.text('Sam owes you'));
      await _tap(tester, find.text('Details / Bitcoin'));
      final settlement = tester.widget<KitSettlementRecordSheet>(
        find.byType(KitSettlementRecordSheet),
      );
      expect(settlement.amountController?.text, '0.000023');
      await _tap(tester, find.text('Show in sats'));
      expect(settlement.amountController?.text, '2300');
      await _tap(tester, find.text('Show in BTC'));
      expect(settlement.amountController?.text, '0.000023');
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await _close(tester, deps);
    }
  });

  testWidgets('language switcher updates live in 1 frame and persists', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final deps = await tester.runAsync(
      () => AppDependencies.open(inMemory: true),
    );
    try {
      await tester.runAsync(() async {
        final group = await deps!.workspace.create(
          title: 'Yerevan',
          members: const [(name: 'Alex', weight: 1), (name: 'Sam', weight: 1)],
          currency: Currency.eur,
          policy: AccountingPolicy.twoPocketFiatPreserved,
        );
        await deps.workspace.activate(group);
      });
      await tester.pumpWidget(
        BagatelleApp(dependencies: deps, initialLocale: const Locale('fr')),
      );
      await _awaitWidget(tester, find.text('Dépenses'));

      // Open Réglages -> Langue -> Հայերեն
      await _tap(tester, find.bySemanticsLabel('Menu'));
      await _tap(tester, find.text('Langue'));
      await _tap(tester, find.text('Հայերեն'));
      await _awaitWidget(tester, find.text('Ծախսեր'));
      expect(find.text('Հաշվեկշիռ'), findsOneWidget);

      // Verify persisted in uiPreferences
      final prefs = await tester.runAsync(
        () => deps!.workspace.readUiPreferences(),
      );
      expect(prefs?['languageCode'], 'hy');

      // Re-mount app with initialLocale: null and verify 'hy' is restored
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(BagatelleApp(dependencies: deps));
      await _awaitWidget(tester, find.text('Ծախսեր'));
      expect(find.text('Հաշվեկշիռ'), findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await _close(tester, deps!);
    }
  });
}
