import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart';
import 'package:primitives/primitives.dart';

import 'fixtures.dart';

void main() {
  testWidgets('KitCategoryIcon and KitCategoryStrip render all 8 categories', (
    tester,
  ) async {
    KitCategoryKind? selected = KitCategoryKind.general;
    await pumpKit(
      tester,
      StatefulBuilder(
        builder: (_, setState) => Column(
          children: [
            KitCategoryStrip(
              selected: selected,
              onSelected: (kind) => setState(() => selected = kind),
            ),
            KitExpenseListTile(
              title: 'Boulangerie',
              payer: 'Camille',
              amount: euro(1250),
              categoryKind: selected,
            ),
          ],
        ),
      ),
    );
    expect(find.byType(KitCategoryIcon), findsNWidgets(9));
    await tester.tap(find.text('Resto / Bar'));
    await tester.pumpAndSettle();
    expect(selected, KitCategoryKind.food);
  });

  testWidgets(
    'KitKineticKeypadSheet 4-mode split, steppers and add participant',
    (tester) async {
      final title = TextEditingController();
      final exactA = TextEditingController(text: '10,00');
      final exactB = TextEditingController(text: '20,00');
      final pctA = TextEditingController(text: '50');
      final pctB = TextEditingController(text: '50');
      addTearDown(() {
        title.dispose();
        exactA.dispose();
        exactB.dispose();
        pctA.dispose();
        pctB.dispose();
      });
      final m0 = MemberId('m0');
      final m1 = MemberId('m1');
      var mode = KitSplitMode.equal;
      final weights = {m0: 1, m1: 1};
      var added = 0;
      var datePicked = 0;

      await pumpKit(
        tester,
        StatefulBuilder(
          builder: (_, setState) => KitKineticKeypadSheet(
            amount: const KitAmount.draft('30,00', KitPocket.eur),
            titleController: title,
            kind: ExpenseKind.expense,
            isEditing: true,
            submitLabel: 'Enregistrer',
            dateLabel: 'Hier',
            onPickDate: () => datePicked++,
            category: KitCategoryKind.food,
            onCategoryChanged: (_) {},
            onKindChanged: (_) {},
            onDigitsChanged: (_) {},
            onDismiss: () {},
            participants: [
              KitSplitParticipant(
                id: m0,
                name: 'Camille',
                weight: weights[m0]!,
              ),
              KitSplitParticipant(id: m1, name: 'Jules', weight: weights[m1]!),
            ],
            splitMode: mode,
            onSplitModeChanged: (next) => setState(() => mode = next),
            onWeightChanged: (id, w) => setState(() => weights[id] = w),
            exactAmountControllers: {m0: exactA, m1: exactB},
            remainingAmount: euro(0),
            remainingIsZero: true,
            percentageControllers: {m0: pctA, m1: pctB},
            totalPercentageLabel: 'Total : 100 %',
            percentageIsComplete: true,
            onAddParticipant: () => added++,
          ),
        ),
      );

      expect(find.text('Modifier la dépense'), findsOneWidget);
      expect(find.text('Enregistrer'), findsOneWidget);
      await tester.tap(find.text('Hier'));
      await tester.pumpAndSettle();
      expect(datePicked, 1);

      await tester.tap(find.text('Payé par toi · Pour tous ›'));
      await tester.pumpAndSettle();
      expect(find.text('Équitablement'), findsOneWidget);
      expect(find.text('En parts'), findsOneWidget);
      expect(find.text('Montants'), findsOneWidget);
      expect(find.text('%'), findsOneWidget);

      await tester.tap(find.text('En parts'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Ajouter une part à Camille'));
      await tester.pumpAndSettle();
      expect(weights[m0], 2);

      await tester.ensureVisible(find.text('Montants'));
      await tester.tap(find.text('Montants'));
      await tester.pumpAndSettle();
      expect(find.text('Reste à répartir : '), findsOneWidget);

      await tester.ensureVisible(find.text('%'));
      await tester.tap(find.text('%'));
      await tester.pumpAndSettle();
      expect(find.text('Total : 100 %'), findsOneWidget);

      await tester.tap(find.text('+ Ajouter un participant'));
      await tester.pumpAndSettle();
      expect(added, 1);
    },
  );

  testWidgets('StaySummaryStrip shows group total, filter bar and no T_now', (
    tester,
  ) async {
    final search = TextEditingController();
    addTearDown(search.dispose);
    MemberId? pickedMember;
    var showTravel = false;
    await pumpKit(
      tester,
      StatefulBuilder(
        builder: (_, setState) => Column(
          children: [
            KitStaySummaryStrip(share: euro(4250), groupTotal: euro(12750)),
            KitDisclosureControl(
              'Et si gardé en bitcoin',
              expanded: showTravel,
              onTap: () => setState(() => showTravel = !showTravel),
            ),
            if (showTravel)
              KitTimeTravelCard(
                frozen: euro(4250),
                current: euro(4500),
                delta: KitAmount(BigInt.from(250), KitPocket.eur, signed: true),
              ),
            KitExpenseFilterBar(
              searchController: search,
              participants: [(id: MemberId('m0'), name: 'Camille')],
              selectedParticipant: pickedMember,
              onParticipantSelected: (id) => setState(() => pickedMember = id),
            ),
          ],
        ),
      ),
    );
    expect(find.text('Total du groupe'), findsOneWidget);
    expect(find.text('Ma part'), findsOneWidget);
    await tester.tap(find.text('Et si gardé en bitcoin'));
    await tester.pumpAndSettle();
    expect(find.text('Valeur aujourd’hui'), findsOneWidget);
    expect(find.textContaining('T_now'), findsNothing);

    await tester.tap(find.text('Rechercher'));
    await tester.pumpAndSettle();
    expect(find.byType(KitTextInput), findsOneWidget);
    await tester.tap(find.text('Camille'));
    await tester.pumpAndSettle();
    expect(pickedMember, MemberId('m0'));
  });

  testWidgets(
    'TotemSculpture keeps zero-balance member, 1-tap settlement & floating toast',
    (tester) async {
      var quickPaid = 0;
      var details = 0;
      var undone = 0;
      final m0 = MemberId('m0');
      final m1 = MemberId('m1');
      final m2 = MemberId('m2');
      await pumpKit(
        tester,
        Stack(
          children: [
            ListView(
              children: [
                KitPersonalBalance(eyebrow: 'On te doit', balance: euro(4250)),
                KitTotemSculpture(
                  balances: [
                    KitTotemBalance(
                      id: m0,
                      name: 'Camille',
                      initials: 'CA',
                      amount: euro(4250, signed: true),
                      extent: 1,
                    ),
                    KitTotemBalance(
                      id: m1,
                      name: 'Jules',
                      initials: 'JU',
                      amount: euro(-4250, signed: true),
                      extent: -1,
                    ),
                    KitTotemBalance(
                      id: m2,
                      name: 'Sam',
                      initials: 'SA',
                      amount: euro(0),
                      extent: 0,
                    ),
                  ],
                  onExplain: (_) {},
                ),
                KitSettlementActionCard(
                  from: 'Jules',
                  to: 'Camille',
                  amount: euro(4250),
                  onQuickMarkPaid: () => quickPaid++,
                  onRecord: () => details++,
                ),
              ],
            ),
            KitFloatingToast(
              message: 'Remboursement enregistré',
              actionLabel: 'Annuler',
              onAction: () => undone++,
            ),
          ],
        ),
      );
      expect(find.text('On te doit'), findsOneWidget);
      expect(find.text('Sam'), findsOneWidget);
      expect(find.byKey(Key('kit-totem-zero-$m2')), findsOneWidget);
      expect(find.byKey(Key('kit-totem-bar-$m2')), findsNothing);

      await tester.tap(find.text('Marquer comme payé'));
      await tester.pumpAndSettle();
      expect(quickPaid, 1);
      await tester.tap(find.text('Détails / Bitcoin'));
      await tester.pumpAndSettle();
      expect(details, 1);
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(undone, 1);
    },
  );
}
