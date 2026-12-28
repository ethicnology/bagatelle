import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart';

import 'fixtures.dart';

void main() {
  testWidgets('Currency toggles ignore taps while busy', (tester) async {
    final selections = <bool>[];
    await pumpKit(
      tester,
      KitSettlementRecordSheet(
        transfer: 'Sam → Alex',
        amount: euro(100),
        busy: true,
        onUseBitcoin: selections.add,
        onDismiss: () {},
        onRecord: (_) {},
      ),
      settle: false,
    );
    await tester.tap(find.text('Options Bitcoin & Preuve (optionnel)'));
    await tester.pump();
    await tester.tap(find.text('En EUR'));
    await tester.tap(find.text('En sats · Au cours actuel'));
    await tester.pump();
    expect(selections, isEmpty);
  });

  testWidgets('recording zero shows a hint and does not submit', (
    tester,
  ) async {
    final records = <KitEvidenceInput?>[];
    await pumpKit(
      tester,
      KitSettlementRecordSheet(
        transfer: 'Sam → Alex',
        amount: euro(0),
        canRecord: false,
        onDismiss: () {},
        onRecord: records.add,
      ),
    );
    await tester.tap(find.text("J'ai réglé").last);
    await tester.pump();
    expect(find.text('Saisis un montant supérieur à zéro.'), findsOneWidget);
    expect(records, isEmpty);
  });

  for (final (role, cta) in [
    (true, "J'ai payé"),
    (false, "J'ai reçu"),
    (null, "J'ai réglé"),
  ]) {
    testWidgets('Settlement card and sheet use $cta', (tester) async {
      await pumpKit(
        tester,
        Center(
          child: KitSettlementActionCard(
            from: 'Sam',
            to: 'Alex',
            amount: sats(100),
            viewerIsPayer: role,
            onRecord: () {},
          ),
        ),
      );
      expect(find.text(cta), findsOneWidget);
      await pumpKit(
        tester,
        KitSettlementRecordSheet(
          transfer: 'Sam → Alex',
          amount: sats(100),
          viewerIsPayer: role,
          onDismiss: () {},
          onRecord: (_) {},
        ),
      );
      expect(find.text(cta), findsNWidgets(2));
      expect(find.text('×'), findsOneWidget);
    });
  }

  testWidgets('Proof classifies references and asks about ambiguous hex', (
    tester,
  ) async {
    const matchingHash =
        '66687aadf862bd776c8fc18b8e9f8e20089714856ee233b3902a591d0d5f2925';
    final records = <KitEvidenceInput?>[];
    final changes = <KitEvidenceInput?>[];
    await pumpKit(
      tester,
      KitSettlementRecordSheet(
        transfer: 'Sam → Alex',
        amount: sats(100),
        expectedPaymentHashHex: matchingHash,
        onDismiss: () {},
        onRecord: records.add,
        onEvidenceChanged: changes.add,
      ),
    );
    Future<void> tap(String label) async {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    Future<void> enter(String value) async {
      await tester.enterText(find.byType(EditableText), value);
      await tester.pumpAndSettle();
    }

    await tap('Joindre une preuve');
    expect(find.bySemanticsLabel('Preuve (optionnelle)'), findsOneWidget);
    final ambiguous = 'a' * 64;
    await enter(ambiguous);
    expect(changes.last, isNull);
    await tap("J'ai réglé");
    expect(records, isEmpty);
    await tap('Préimage');
    expect(changes.last, isNull);
    expect(find.text('Préimage vérifiée'), findsNothing);
    await tap('Hash de paiement');
    expect(changes.last?.kind, KitEvidenceKind.lightning);
    expect(changes.last?.text, ambiguous);
    await tap('Txid');
    expect(changes.last?.kind, KitEvidenceKind.onChainReference);
    expect(changes.last?.shareTxid, isFalse);
    await tap('Partager txid avec le groupe');
    expect(changes.last?.shareTxid, isTrue);
    await enter('$ambiguous:1');
    expect(changes.last?.kind, KitEvidenceKind.onChainReference);
    expect(changes.last?.shareTxid, isFalse);
    await enter('lightning:lnbc1example');
    expect(changes.last?.kind, KitEvidenceKind.lightning);
    expect(changes.last?.text, 'lnbc1example');
    await enter('Reçu bancaire');
    expect(changes.last?.kind, KitEvidenceKind.externalReference);
    final preimage = '0' * 64;
    await enter(preimage);
    expect(find.text('Préimage vérifiée'), findsOneWidget);
    await tap("J'ai réglé");
    expect(records.single?.kind, KitEvidenceKind.lightning);
    expect(records.single?.text, '$matchingHash $preimage');
  });
}
