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
    expect(sats(7000).spoken, '7 000 sats');
    expect(sats(7000).plainText, '7\u202F000 sats');
  });

  testWidgets('Vector glyph is excluded and parent announces sats once', (
    tester,
  ) async {
    await pumpKit(
      tester,
      Center(child: KitFormattedAmount(amount: sats(7000))),
    );
    expect(find.byType(KitSatoshiGlyph), findsOneWidget);
    expect(find.byType(KitBitcoinGlyph), findsNothing);
    expect(
      find.descendant(
        of: find.byType(KitSatoshiGlyph),
        matching: find.byType(ExcludeSemantics),
      ),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('7 000 sats'), findsOneWidget);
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
    expect(find.byType(KitSatoshiGlyph), findsOneWidget);
    expect(find.byType(KitBitcoinGlyph), findsNothing);
    expect(find.textContaining('sats', findRichText: true), findsNothing);
  });

  testWidgets(
    'Narrow amounts keep their vector without shrinking below the floor',
    (tester) async {
      final amount = sats(7000);
      for (final width in [390.0, 105.0, 70.0, 35.0]) {
        await pumpKit(
          tester,
          Center(
            child: SizedBox(
              width: width,
              child: KitFormattedAmount(
                amount: amount,
                style: const TextStyle(fontSize: 38),
              ),
            ),
          ),
        );
        final mark = find.byType(KitSatoshiGlyph);
        expect(mark, findsOneWidget);
        expect(
          tester.widget<KitSatoshiGlyph>(mark).fontSize,
          greaterThanOrEqualTo(11.5),
        );
        expect(find.byType(KitBitcoinGlyph), findsNothing);
        final text = find.descendant(
          of: find.byType(KitFormattedAmount),
          matching: find.byType(Text),
        );
        expect(
          tester.widget<Text>(text).style!.fontSize,
          greaterThanOrEqualTo(11.5),
        );
        expect(find.byType(FittedBox), findsNothing);
      }
    },
  );

  testWidgets('A 14sp sats pill has one vector and one unit label', (
    tester,
  ) async {
    await pumpKit(
      tester,
      const KitPocketLabel(KitPocket.sats, style: TextStyle(fontSize: 14)),
    );
    expect(find.byType(KitSatoshiGlyph), findsOneWidget);
    expect(find.byType(KitBitcoinGlyph), findsNothing);
    expect(
      find.textContaining(RegExp(r'^\uFFFC\u202Fsats$'), findRichText: true),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('sats'), findsOneWidget);
  });

  testWidgets(
    'An expense shows one amount and preserves the rest in semantics',
    (tester) async {
      await pumpKit(
        tester,
        Center(
          child: KitExpenseListTile(
            title: 'Train',
            payer: 'Nadia',
            amount: euro(2000),
            verification: VerificationStatus.payeeConfirmed,
          ),
        ),
      );
      expect(find.byType(KitFormattedAmount), findsOneWidget);
      expect(find.text('Train'), findsOneWidget);
      expect(find.text('Payé par Nadia'), findsOneWidget);
      expect(find.text('Confirmé'), findsNothing);
      expect(
        find.bySemanticsLabel(RegExp(r'20,00 euros.*Confirmé')),
        findsOneWidget,
      );
    },
  );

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

  test('Only HTTPS and private HTTP invitations are accepted', () {
    for (final authority in [
      'localhost:8080',
      '127.0.0.1',
      '[::1]:3000',
      '100.64.0.1',
      '100.127.255.254',
      '192.168.0.1',
      '10.20.30.40',
      '172.16.0.1',
      '172.31.255.254',
    ]) {
      final link = Uri.parse('http://$authority/#invite');
      expect(KitGroupInvite(link).link, link);
    }
    expect(
      KitGroupInvite(Uri.parse('https://example.test/#invite')).link.scheme,
      'https',
    );
    for (final authority in [
      'example.test',
      'localhost.example.test',
      '192.168.0.1.example.test',
      '127.0.0.2',
      '172.15.0.1',
      '172.32.0.1',
      '100.63.255.254',
      '100.128.0.1',
      'user@10.0.0.1',
    ]) {
      expect(
        () => KitGroupInvite(Uri.parse('http://$authority/#invite')),
        throwsFormatException,
      );
    }
  });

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
      expect(find.text('Partager le résumé'), findsNothing);
      expect(find.text('Jules doit 7\u202F000 sats à Camille.'), findsNothing);
      await tester.tap(find.text('Résumé texte (WhatsApp / Signal)'));
      await tester.pumpAndSettle();
      expect(
        find.text('Jules doit 7\u202F000 sats à Camille.'),
        findsOneWidget,
      );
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

  for (final width in [320.0, 360.0, 390.0, 412.0]) {
    testWidgets('compact invitation QR uses all $width logical pixels', (
      tester,
    ) async {
      await pumpKit(
        tester,
        ListView(
          children: [
            KitInvitePass(
              group: 'QR fixture',
              invite: KitGroupInvite(
                Uri.parse('bagatelle://invite#bagatelle=v1.example'),
              ),
              onCopyLink: (_) {},
              summary: '',
              compact: true,
            ),
          ],
        ),
        size: Size(width, 640),
      );
      final qr = find.byType(KitQrCode);
      expect(tester.getTopLeft(qr).dx, 0);
      expect(tester.getSize(qr), Size.square(width));
    });
  }

  testWidgets('landscape invitation QR fits in the available height', (
    tester,
  ) async {
    await pumpKit(
      tester,
      ListView(
        children: [
          KitInvitePass(
            group: 'QR fixture',
            invite: KitGroupInvite(
              Uri.parse('bagatelle://invite#bagatelle=v1.example'),
            ),
            onCopyLink: (_) {},
            summary: '',
            compact: true,
            qrMaxHeight: 210,
          ),
        ],
      ),
      size: const Size(844, 390),
    );
    expect(tester.getSize(find.byType(KitQrCode)), const Size(210, 210));
    expect(tester.getTopLeft(find.byType(KitQrCode)).dx, 317);
  });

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
      await tester.tap(find.text('Options Bitcoin & Preuve (optionnel)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Joindre une preuve'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), '${'a' * 64}:0');
      await tester.pumpAndSettle();
      await tester.tap(find.text("J'ai réglé").last);
      expect(records.single?.kind, KitEvidenceKind.onChainReference);
      expect(records.single?.shareTxid, isFalse);
      await tester.tap(find.text('Partager txid avec le groupe'));
      await tester.pumpAndSettle();
      await tester.tap(find.text("J'ai réglé").last);
      expect(records.last?.shareTxid, isTrue);
      expect(find.byType(KitQrCode), findsNothing);
    },
  );
}
