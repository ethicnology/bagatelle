import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart';
import 'package:primitives/primitives.dart';

import 'fixtures.dart';

double contrast(Color a, Color b) {
  final x = a.computeLuminance();
  final y = b.computeLuminance();
  return x > y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
}

void main() {
  test('Exact color slots, distinct identities through 16 and high-contrast keylines', () {
    const oled = KitColors(KitBrightness.oled);
    const paper = KitColors(KitBrightness.paper);
    final slots = <(Color, KitEdgePattern)>{};
    for (var i = 0; i < 16; i++) {
      final member = MemberId('m$i');
      final hue = oled.participantHue(member);
      expect(hue, KitColors.participantHues[i % 8]);
      expect(hue, paper.participantHue(member));
      expect(
        oled.participantPattern(member),
        KitEdgePattern.values[(i + i ~/ 8) % 8],
      );
      expect(slots.add((hue, oled.participantPattern(member))), isTrue);
      expect(contrast(hue, oled.field), greaterThanOrEqualTo(6.6));
      // Exact paper hues do not meet 4.5:1 against the raw canvas. They
      // use a dark structural keyline, and the halo is evaluated as a pair.
      expect(contrast(paper.ink, paper.field), greaterThanOrEqualTo(6.6));
      expect(
        [
          contrast(hue, paper.ink),
          contrast(hue, paper.field),
        ].any((ratio) => ratio >= 6.6),
        isTrue,
      );
    }
    expect(contrast(paper.secondary, paper.field), greaterThanOrEqualTo(4.5));
    expect(
      contrast(KitColors.coral, KitColors.onCoral),
      greaterThanOrEqualTo(7.4),
    );
  });

  test('Golos clamps OLED weights and uses exact amount hierarchy', () {
    const type = KitTypography(KitColors(KitBrightness.oled));
    expect(type.body.fontFamily, 'packages/kit/GolosText');
    expect(type.body.fontVariations?.single.value, 500);
    expect(type.caption.fontSize, 12);
    expect(type.amountHero.fontSize, 64);
    expect(type.amountHero.height! * 64, 68);
    expect(type.amountBalanceHero.fontSize, 44);
    expect(type.amountLarge.height! * 38, closeTo(42, .000001));
    expect(type.amountMedium.height! * 22, closeTo(26, .000001));
  });

  test('Exact amounts group with narrow no-break space and never round', () {
    final amount = KitAmount(
      BigInt.parse('9876543210123456789'),
      KitPocket.eur,
      signed: true,
    );
    expect(
      amount.plainText,
      '+98\u202F765\u202F432\u202F101\u202F234\u202F567,89 €',
    );
    expect(sats(7000).spoken, '7 000 satoshis');
    expect(sats(7000).plainText, '7\u202F000 sats');
  });

  testWidgets('Vector glyph is excluded and parent announces sats once', (
    tester,
  ) async {
    await pumpKit(
      tester,
      Center(child: KitFormattedAmount(amount: sats(7000))),
    );
    expect(find.byType(KitBitcoinGlyph), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(KitBitcoinGlyph),
        matching: find.byType(ExcludeSemantics),
      ),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('7 000 satoshis'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('₿')), findsNothing);
    await pumpKit(
      tester,
      Center(
        child: KitFormattedAmount(
          amount: sats(7000),
          style: const TextStyle(fontSize: 13),
        ),
      ),
    );
    expect(find.byType(KitBitcoinGlyph), findsNothing);
    expect(
      find.text('7\u202F000\u00A0sats', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets(
    'Tab list excludes the add command; keyboard activates each control',
    (tester) async {
      final activations = <Object>[];
      await pumpKit(
        tester,
        Align(
          alignment: Alignment.bottomCenter,
          child: KitBottomCommandBar(
            activeTab: KitTab.expenses,
            onTabChanged: activations.add,
            onAddExpense: () => activations.add('add'),
          ),
        ),
      );
      final tabBar = tester.getSemantics(
        find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              widget.properties.role == SemanticsRole.tabBar,
        ),
      );
      final labels = <String>[];
      tabBar.visitChildren((node) {
        expect(node.getSemanticsData().role, SemanticsRole.tab);
        labels.add(node.label);
        return true;
      });
      expect(labels, unorderedEquals(['Dépenses', 'Soldes']));
      for (final label in ['Dépenses', 'Soldes', 'Ajouter une dépense']) {
        final rect = tester.getRect(find.bySemanticsLabel(label));
        expect(rect.width, greaterThanOrEqualTo(48));
        expect(rect.height, greaterThanOrEqualTo(48));
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
      }
      expect(activations, [KitTab.expenses, KitTab.balances, 'add']);
    },
  );

  testWidgets(
    'QR exists only on an invite and the text summary excludes its capability',
    (tester) async {
      final groupLink = Uri.parse(
        'https://bagatelle.invalid/#/join/v1.EXAMPLE',
      );
      final invite = KitGroupInvite(groupLink);
      Uri? copied;
      String? shared;
      await pumpKit(
        tester,
        Center(
          child: KitInvitePass(
            group: 'Lisbonne',
            invite: invite,
            onCopyLink: (link) => copied = link,
            summary: 'Jules doit 7\u202F000 sats à Camille.',
            onShareSummary: (message) => shared = message,
          ),
        ),
      );
      expect(
        find.descendant(
          of: find.byType(KitInvitePass),
          matching: find.byType(KitQrCode),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Copier le lien'));
      expect(copied, groupLink);
      await tester.tap(find.text('Partager le résumé'));
      expect(shared, 'Jules doit 7\u202F000 sats à Camille.');
      expect(shared, isNot(contains(groupLink.fragment)));
      expect(
        () => KitGroupInvite(Uri.parse('lightning:lnbc1example')),
        throwsFormatException,
      );
      expect(
        () => KitGroupInvite(Uri.parse('https://bagatelle.invalid/')),
        throwsFormatException,
      );
    },
  );

  testWidgets(
    'Settlement evidence on-chain sharing defaults off and makes no QR',
    (tester) async {
      final records = <KitEvidenceInput?>[];
      await pumpKit(
        tester,
        KitSettlementRecordSheet(
          transfer: 'Jules → Camille',
          amount: euro(4250),
          onDismiss: () {},
          onRecord: records.add,
        ),
      );
      expect(find.byType(KitQrCode), findsNothing);
      await tester.tap(find.text('Joindre une preuve ▾'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Réf. on-chain txid:vout'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), 'référence-fictive:0');
      await tester.tap(find.text('Marquer réglé').last);
      expect(records.single?.kind, KitEvidenceKind.onChainReference);
      expect(records.single?.shareTxid, isFalse);
      await tester.tap(find.text('□ Partager txid avec le groupe'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Marquer réglé').last);
      expect(records.last?.shareTxid, isTrue);
      expect(find.byType(KitQrCode), findsNothing);
    },
  );
}
