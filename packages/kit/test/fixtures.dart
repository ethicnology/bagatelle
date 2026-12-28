import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart';
import 'package:primitives/primitives.dart';

const captureKey = ValueKey('kit-raster');

Future<void> pumpKit(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(390, 844),
  KitBrightness brightness = KitBrightness.oled,
  bool settle = true,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    WidgetsApp(
      color: KitColors(brightness).field,
      debugShowCheckedModeBanner: false,
      home: RepaintBoundary(
        key: captureKey,
        child: KitTheme(brightness: brightness, child: child),
      ),
      pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
        settings: settings,
        pageBuilder: (context, _, _) => builder(context),
      ),
    ),
  );
  if (settle) await tester.pumpAndSettle();
}

KitAmount euro(int units, {bool signed = false}) =>
    KitAmount(BigInt.from(units), KitPocket.eur, signed: signed);

KitAmount sats(int units) => KitAmount(BigInt.from(units), KitPocket.sats);

const names = [
  'Camille',
  'Jules',
  'Nadia',
  'Alex',
  'Sam',
  'Lou',
  'Noa',
  'Jo',
  'Sacha',
];

List<KitTotemBalance> sampleBalances(int count) => [
  for (var i = 0; i < count; i++)
    KitTotemBalance(
      id: MemberId('m$i'),
      name: names[i],
      initials: names[i][0],
      amount: euro(
        [11350, -4250, -7100, 2533, -1500, -1033, 300, -400, 100][i],
        signed: true,
      ),
      extent: [1.0, -.43, -.62, .43, -.23, -.16, .1, -.13, .03][i],
    ),
];

List<KitSplitParticipant> sampleSplit() => [
  for (var i = 0; i < 4; i++)
    KitSplitParticipant(
      id: MemberId('m$i'),
      name: names[i],
      weight: i == 0 ? 2 : 1,
    ),
];

Widget sampleExpenses() => ListView(
  key: const PageStorageKey('expenses-list'),
  padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
  children: [
    KitPersonalBalance(
      eyebrow: 'On te doit',
      balance: euro(11350, signed: true),
      pendingLabel: '1 élément à confirmer ›',
      onReview: () {},
    ),
    KitOtherPocketRow(
      summary: 'Bitcoin · Tu dois',
      amount: sats(7000),
      onTap: () {},
    ),
    KitStaySummaryStrip(
      share: euro(4400),
      groupTotal: euro(13450),
      compactLabels: ('Groupe', 'Ta part'),
      onOpenBreakdown: () {},
    ),
    const Text('Aujourd’hui'),
    KitExpenseListTile(
      title: 'Dîner au marché',
      payer: 'Camille',
      amount: euro(12000),
      categoryKind: KitCategoryKind.food,
      verification: VerificationStatus.preimageVerified,
      onTap: () {},
    ),
    KitExpenseListTile(
      title: 'Métro',
      payer: 'Jules',
      amount: euro(1450),
      onTap: () {},
    ),
    const Text('Hier'),
    KitExpenseListTile(
      title: 'Retiré',
      redacted: true,
      payer: 'Nadia',
      amount: sats(7000),
      onTap: () {},
    ),
  ],
);

Widget sampleSoldes() => ListView(
  key: const PageStorageKey('balances-list'),
  padding: const EdgeInsets.symmetric(horizontal: 20),
  children: [
    KitPocketSelector(
      pockets: const [KitPocket.eur, KitPocket.sats],
      active: KitPocket.eur,
      onChanged: (_) {},
      segmentLabels: (pocket) => (title: pocket.code, destination: pocket.code),
    ),
    KitTotemSculpture(balances: sampleBalances(3), onExplain: (_) {}),
    KitSettlementActionCard(
      from: 'Jules',
      to: 'Camille',
      amount: euro(4250),
      onRequest: () {},
      onRecord: () {},
    ),
  ],
);

KitKineticKeypadSheet sampleEntry(
  TextEditingController controller, {
  KitAmount? amount,
  VoidCallback? onDismiss,
}) => KitKineticKeypadSheet(
  amount: amount ?? const KitAmount.draft('42,50', KitPocket.eur),
  titleController: controller,
  kind: ExpenseKind.expense,
  onKindChanged: (_) {},
  onDigitsChanged: (_) {},
  onDismiss: onDismiss ?? () {},
  onPocket: () {},
  onPasteBolt11: () {},
  onPayer: () {},
  participants: sampleSplit(),
  onWeightChanged: (_, _) {},
  onResetWeights: () {},
  frozenEquivalent: sats(45210),
  onSubmit: () {},
);
