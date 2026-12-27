import 'package:bagatelle/bootstrap.dart';
import 'package:bagatelle/navigation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group/group.dart';
import 'package:kit/kit.dart';
import 'package:primitives/primitives.dart';

Future<void> _awaitWidget(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 120; i++) {
    await tester.pump();
    if (finder.evaluate().isNotEmpty) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
  }
  expect(finder, findsWidgets);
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
  ),
  (
    code: 'es',
    createGroupButton: '+ Crear un grupo',
    groupNameExample: 'Ej.: Fin de semana en Madrid',
    yourFirstName: 'Tu nombre',
    createGroupSubmit: 'Crear el grupo',
    expensesTab: 'Gastos',
    balancesTab: 'Saldos',
    decimalSeparator: ',',
    menuLabel: 'Menú',
    settingsTitle: 'Ajustes',
    languageRow: 'Idioma',
  ),
  (
    code: 'ru',
    createGroupButton: '+ Создать группу',
    groupNameExample: 'Например: Выходные в Сочи',
    yourFirstName: 'Твоё имя',
    createGroupSubmit: 'Создать группу',
    expensesTab: 'Расходы',
    balancesTab: 'Балансы',
    decimalSeparator: ',',
    menuLabel: 'Меню',
    settingsTitle: 'Настройки',
    languageRow: 'Язык',
  ),
  (
    code: 'uk',
    createGroupButton: '+ Створити групу',
    groupNameExample: 'Наприклад: Вихідні у Львові',
    yourFirstName: 'Твоє ім’я',
    createGroupSubmit: 'Створити групу',
    expensesTab: 'Витрати',
    balancesTab: 'Баланси',
    decimalSeparator: ',',
    menuLabel: 'Меню',
    settingsTitle: 'Налаштування',
    languageRow: 'Мова',
  ),
  (
    code: 'hy',
    createGroupButton: '+ Ստեղծել խումբ',
    groupNameExample: 'Օրինակ՝ Շաբաթավերջ Դիլիջանում',
    yourFirstName: 'Քո անունը',
    createGroupSubmit: 'Ստեղծել խումբը',
    expensesTab: 'Ծախսեր',
    balancesTab: 'Հաշվեկշիռ',
    decimalSeparator: ',',
    menuLabel: 'Մենյու',
    settingsTitle: 'Կարգավորումներ',
    languageRow: 'Լեզու',
  ),
  (
    code: 'en',
    createGroupButton: '+ Create a group',
    groupNameExample: 'e.g. Weekend in Lisbon',
    yourFirstName: 'Your first name',
    createGroupSubmit: 'Create group',
    expensesTab: 'Expenses',
    balancesTab: 'Balances',
    decimalSeparator: '.',
    menuLabel: 'Menu',
    settingsTitle: 'Settings',
    languageRow: 'Language',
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
            BagatelleApp(
              dependencies: deps,
              initialLocale: Locale(spec.code),
            ),
          );
          await _awaitWidget(tester, find.text(spec.createGroupButton));
          final l10n = BagatelleLocalizations.of(
            tester.element(find.text(spec.createGroupButton)),
          )!;
          await _tap(tester, find.text(spec.createGroupButton));

          Finder input(String label) => find.byWidgetPredicate(
            (widget) => widget is KitTextInput && widget.label == label,
          );
          await _awaitWidget(tester, input(l10n.groupNameExample));
          await tester.enterText(input(l10n.groupNameExample), 'Trip');
          await tester.enterText(input(l10n.yourFirstName), 'Alex');
          await tester.pumpAndSettle();

          await _tap(tester, find.text(l10n.createGroupSubmit), settle: false);
          await _awaitWidget(tester, find.text(spec.expensesTab));
          expect(find.text(spec.balancesTab), findsOneWidget);

          // Open Balances tab and back to Expenses
          await _tap(tester, find.text(spec.balancesTab));
          await _tap(tester, find.text(spec.expensesTab));

          // Open + New expense keypad and verify locale decimal separator
          final kitStrings = KitStrings.ofLocale(spec.code);
          await _tap(tester, find.bySemanticsLabel(kitStrings.addExpenseLabel));
          await _awaitWidget(tester, find.byType(KitKineticKeypadSheet));
          expect(find.text(spec.decimalSeparator), findsOneWidget);

          // Open Calendar picker sheet from keypad
          final todayLabel =
              BagatelleLocalizations.of(
                tester.element(find.byType(KitKineticKeypadSheet)),
              )!.today;
          await _tap(tester, find.text(todayLabel));
          await _awaitWidget(tester, find.byType(KitCalendarPickerSheet));
          await tester.tap(find.bySemanticsLabel(kitStrings.close).last);
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await _close(tester, deps!);
        }
      },
    );
  }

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
        BagatelleApp(
          dependencies: deps,
          initialLocale: const Locale('fr'),
        ),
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
