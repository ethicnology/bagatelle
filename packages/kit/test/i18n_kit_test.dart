import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart';
import 'package:primitives/primitives.dart';

const _locales = [
  KitStrings.fr(),
  KitStrings.es(),
  KitStrings.ru(),
  KitStrings.uk(),
  KitStrings.hy(),
  KitStrings.en(),
];

Widget _harness({
  required KitStrings strings,
  required Size size,
  double textScale = 1.0,
  BitcoinUnit bitcoinUnit = BitcoinUnit.sats,
  required Widget child,
}) => MediaQuery(
  data: MediaQueryData(
    size: size,
    textScaler: TextScaler.linear(textScale),
  ),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: Localizations(
      locale: Locale(strings.languageCode),
      delegates: const [DefaultWidgetsLocalizations.delegate],
      child: KitTheme(
        strings: strings,
        bitcoinUnit: bitcoinUnit,
        child: child,
      ),
    ),
  ),
);

void main() {
  test('invitations and entry guidance use informal address', () {
    const fr = KitStrings.fr();
    const ru = KitStrings.ru();
    const uk = KitStrings.uk();
    const hy = KitStrings.hy();
    expect(
      [
        fr.localLinkWarning,
        fr.enterInvoiceOrHashThenPreimage,
        ru.localLinkWarning,
        ru.qrUnavailable,
        uk.localLinkWarning,
        uk.qrUnavailable,
        hy.localLinkWarning,
        hy.qrUnavailable,
        hy.enterInvoiceOrHashThenPreimage,
        hy.chooseBeneficiary,
        hy.chooseAtLeastOneParticipant,
        hy.amountInSatsTapToBtc,
        hy.amountInBtcTapToSats,
      ],
      [
        contains('ouvre-le'),
        startsWith('Saisis '),
        contains('открой её'),
        contains('скопируй ссылку'),
        contains('відкрий його'),
        contains('скопіюй посилання'),
        contains('բացիր'),
        contains('պատճենիր'),
        startsWith('Մուտքագրիր '),
        startsWith('Ընտրիր '),
        startsWith('Ընտրիր '),
        contains('սեղմիր'),
        contains('սեղմիր'),
      ],
    );
  });

  group('NotoSansArmenian font fallback', () {
    testWidgets('KitTypography registers package NotoSansArmenian fallback and renders Armenian text', (
      tester,
    ) async {
      const sample = 'Ծախսեր · Հաշվեկշիռ ֏';
      late TextStyle resolvedStyle;
      await tester.pumpWidget(
        _harness(
          strings: const KitStrings.hy(),
          size: const Size(360, 780),
          child: Builder(
            builder: (context) {
              resolvedStyle = KitTheme.typeOf(context).body;
              return Center(child: Text(sample, style: resolvedStyle));
            },
          ),
        ),
      );
      expect(
        resolvedStyle.fontFamilyFallback,
        contains('packages/kit/NotoSansArmenian'),
      );
      final renderBox = tester.renderObject<RenderBox>(find.text(sample));
      expect(renderBox.size.width, greaterThan(0));
      expect(renderBox.size.height, greaterThan(0));
    });
  });

  group('Locale-aware decimal & grouping formatting', () {
    test('primitives formatBtc / formatBitcoin / parseBitcoinDraft support all locales', () {
      final sats = BigInt.from(123456789012);
      expect(formatBtc(sats), '1\u202f234,56789012 BTC');

      final enSep = numberSeparatorsForLocale('en');
      expect(
        formatBtc(
          sats,
          decimalSeparator: enSep.decimalSeparator,
          groupSeparator: enSep.groupSeparator,
        ),
        '1,234.56789012 BTC',
      );
      expect(
        formatBitcoin(
          BigInt.from(1250000),
          BitcoinUnit.sats,
          decimalSeparator: enSep.decimalSeparator,
          groupSeparator: enSep.groupSeparator,
        ),
        '1,250,000 sats',
      );

      final esSep = numberSeparatorsForLocale('es');
      expect(
        formatBtc(
          sats,
          decimalSeparator: esSep.decimalSeparator,
          groupSeparator: esSep.groupSeparator,
        ),
        '1.234,56789012 BTC',
      );

      expect(formatBtcDraft(BigInt.from(50000000), decimalSeparator: '.'), '0.5');
      expect(formatBtcDraft(BigInt.from(50000000)), '0,5');

      // Both '.' and ',' are accepted in every locale.
      expect(parseBitcoinDraft('0.5', BitcoinUnit.btc), BigInt.from(50000000));
      expect(parseBitcoinDraft('0,5', BitcoinUnit.btc), BigInt.from(50000000));
    });

    testWidgets('KitFormattedAmount uses locale decimal and grouping separators', (
      tester,
    ) async {
      final amount = KitAmount(BigInt.from(123456), KitPocket.eur);
      await tester.pumpWidget(
        _harness(
          strings: const KitStrings.en(),
          size: const Size(320, 120),
          child: Center(child: KitFormattedAmount(amount: amount)),
        ),
      );
      expect(find.textContaining('1,234.56'), findsOneWidget);

      await tester.pumpWidget(
        _harness(
          strings: const KitStrings.es(),
          size: const Size(320, 120),
          child: Center(child: KitFormattedAmount(amount: amount)),
        ),
      );
      expect(find.textContaining('1.234,56'), findsOneWidget);

      await tester.pumpWidget(
        _harness(
          strings: const KitStrings.fr(),
          size: const Size(320, 120),
          child: Center(child: KitFormattedAmount(amount: amount)),
        ),
      );
      expect(find.textContaining('1\u202F234,56'), findsOneWidget);
    });
  });

  group('English BTC semantics', () {
    const size = Size(400, 640);
    final amount = KitAmount(BigInt.from(12500000), KitPocket.sats);

    testWidgets('Totem bars, active balance and other balances announce BTC', (
      tester,
    ) async {
      await tester.pumpWidget(
        _harness(
          strings: const KitStrings.en(),
          size: size,
          bitcoinUnit: BitcoinUnit.btc,
          child: Center(
            child: SizedBox(
              width: size.width,
              child: KitTotemSculpture(
                balances: [
                  for (var i = 0; i < 7; i++)
                    KitTotemBalance(
                      id: MemberId('m$i'),
                      name: 'Member $i',
                      initials: '$i',
                      amount: amount,
                      extent: 0.5,
                    ),
                ],
                onExplain: (_) {},
              ),
            ),
          ),
        ),
      );
      expect(
        find.bySemanticsLabel('Member 0, 0.12500000 BTC. Why this amount?'),
        findsNWidgets(2),
      );
      await tester.tap(find.bySemanticsLabel('+ 1 other'));
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel('Member 6, 0.12500000 BTC. Why this amount?'),
        findsOneWidget,
      );
    });

    testWidgets('Text control announces BTC in its default label', (
      tester,
    ) async {
      await tester.pumpWidget(
        _harness(
          strings: const KitStrings.en(),
          size: size,
          bitcoinUnit: BitcoinUnit.btc,
          child: Center(
            child: KitTextControl('Pay ', amount: amount, onTap: () {}),
          ),
        ),
      );
      expect(find.bySemanticsLabel('Pay 0.12500000 BTC'), findsOneWidget);
    });
  });

  group('KitStrings catalog & Slavic plural rules', () {
    test('ofLocale resolves all 6 locales and falls back to en', () {
      expect(KitStrings.ofLocale('fr').expensesTab, 'Dépenses');
      expect(KitStrings.ofLocale('es').expensesTab, 'Gastos');
      expect(KitStrings.ofLocale('ru').expensesTab, 'Расходы');
      expect(KitStrings.ofLocale('uk').expensesTab, 'Витрати');
      expect(KitStrings.ofLocale('hy').expensesTab, 'Ծախսեր');
      expect(KitStrings.ofLocale('en').expensesTab, 'Expenses');
      expect(KitStrings.ofLocale('de').expensesTab, 'Expenses');
    });

    test('moreOthers applies Russian and Ukrainian plural rules', () {
      const ru = KitStrings.ru();
      expect(ru.moreOthers(1), '+ 1 другой');
      expect(ru.moreOthers(2), '+ 2 других');
      expect(ru.moreOthers(5), '+ 5 других');
      expect(ru.moreOthers(11), '+ 11 других');
      expect(ru.moreOthers(21), '+ 21 другой');

      const uk = KitStrings.uk();
      expect(uk.moreOthers(1), '+ 1 інший');
      expect(uk.moreOthers(2), '+ 2 інших');
      expect(uk.moreOthers(5), '+ 5 інших');
      expect(uk.moreOthers(11), '+ 11 інших');
      expect(uk.moreOthers(21), '+ 21 інший');

      expect(const KitStrings.hy().moreOthers(2), '+ 2 այլ');
      expect(const KitStrings.en().moreOthers(1), '+ 1 other');
      expect(const KitStrings.en().moreOthers(2), '+ 2 others');
      expect(const KitStrings.es().moreOthers(2), '+ 2 otros');
      expect(const KitStrings.fr().moreOthers(2), '+ 2 autres');
    });
  });

  group('Responsive 320dp & 360dp zero-overflow tests across all 6 locales', () {
    for (final strings in _locales) {
      for (final (size, scale) in const [
        (Size(320, 640), 1.0),
        (Size(360, 780), 1.15),
      ]) {
        testWidgets(
          '${strings.languageCode} @ ${size.width.toInt()}x${size.height.toInt()} (${scale}x) renders without overflow',
          (tester) async {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1.0;
            addTearDown(tester.view.reset);

            // 1. AdaptiveScaffold + KitBottomCommandBar
            await tester.pumpWidget(
              _harness(
                strings: strings,
                size: size,
                textScale: scale,
                child: AdaptiveScaffold(
                  groupName: 'Yerevan Trip',
                  expenses: const SizedBox.shrink(),
                  balances: const SizedBox.shrink(),
                  activeTab: KitTab.expenses,
                  onTabChanged: (_) {},
                  onAddExpense: () {},
                  onOpenGroups: () {},
                  onOpenMenu: () {},
                ),
              ),
            );
            expect(tester.takeException(), isNull);
            expect(find.text(strings.expensesTab), findsOneWidget);
            expect(find.text(strings.balancesTab), findsOneWidget);

            // 2. KitCalendarPickerSheet
            await tester.pumpWidget(
              _harness(
                strings: strings,
                size: size,
                textScale: scale,
                child: KitCalendarPickerSheet(
                  initialDate: DateTime(2026, 12, 20),
                  today: DateTime(2026, 12, 26),
                  onSelect: (_) {},
                  onDismiss: () {},
                ),
              ),
            );
            expect(tester.takeException(), isNull);
            expect(find.text(strings.today), findsOneWidget);
            expect(find.text(strings.yesterday), findsOneWidget);

            // 3. KitTotemSculpture with 8 participants (+ 2 others)
            MemberId memberId(int n) => MemberId('m$n');
            final balances = [
              for (var i = 0; i < 8; i++)
                KitTotemBalance(
                  id: memberId(i),
                  name: 'Member $i',
                  initials: 'M$i',
                  amount: KitAmount(BigInt.from((i - 3) * 1500), KitPocket.eur),
                  extent: ((i - 3) / 4).clamp(-1.0, 1.0),
                ),
            ];
            await tester.pumpWidget(
              _harness(
                strings: strings,
                size: size,
                textScale: scale,
                child: SingleChildScrollView(
                  child: KitTotemSculpture(
                    balances: balances,
                    onExplain: (_) {},
                  ),
                ),
              ),
            );
            expect(tester.takeException(), isNull);
            expect(find.text(strings.moreOthers(2)), findsOneWidget);

            // 4. KitExpenseFilterBar
            final searchCtrl = TextEditingController();
            addTearDown(searchCtrl.dispose);
            await tester.pumpWidget(
              _harness(
                strings: strings,
                size: size,
                textScale: scale,
                child: KitExpenseFilterBar(
                  searchController: searchCtrl,
                  participants: [
                    (id: memberId(10), name: 'Alice'),
                    (id: memberId(11), name: 'Bob'),
                  ],
                  onParticipantSelected: (_) {},
                  onCategorySelected: (_) {},
                  onClearCategory: () {},
                ),
              ),
            );
            expect(tester.takeException(), isNull);
            expect(find.text(strings.search), findsOneWidget);

            // 5. KitSettlementRecordSheet
            final settleCtrl = TextEditingController(text: '42');
            addTearDown(settleCtrl.dispose);
            await tester.pumpWidget(
              _harness(
                strings: strings,
                size: size,
                textScale: scale,
                child: KitSettlementRecordSheet(
                  transfer: 'Alice → Bob',
                  amount: KitAmount(BigInt.from(4200), KitPocket.eur),
                  amountController: settleCtrl,
                  onDismiss: () {},
                  onRecord: (_) {},
                  onUseBitcoin: (_) {},
                ),
              ),
            );
            expect(tester.takeException(), isNull);

            // 6. KitKineticKeypadSheet (main + decimal key)
            final titleCtrl = TextEditingController();
            addTearDown(titleCtrl.dispose);
            final participants = [
              KitSplitParticipant(id: memberId(10), name: 'Alice', weight: 1),
              KitSplitParticipant(id: memberId(11), name: 'Bob', weight: 1),
            ];
            await tester.pumpWidget(
              _harness(
                strings: strings,
                size: size,
                textScale: scale,
                child: KitKineticKeypadSheet(
                  amount: const KitAmount.draft('12,5', KitPocket.eur),
                  titleController: titleCtrl,
                  kind: ExpenseKind.expense,
                  onKindChanged: (_) {},
                  onDigitsChanged: (_) {},
                  onDismiss: () {},
                  onPickDate: () {},
                  participants: participants,
                  onWeightChanged: (_, _) {},
                  onSplitModeChanged: (_) {},
                  splitMode: KitSplitMode.equal,
                ),
              ),
            );
            expect(tester.takeException(), isNull);
            expect(find.text(strings.decimalSeparator), findsOneWidget);
            expect(find.text(strings.addButton), findsOneWidget);
          },
        );
      }
    }
  });
}
