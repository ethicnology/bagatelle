import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group/group.dart';
import 'package:kit/kit.dart';
import 'package:ledger/ledger.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';
import 'package:sync/sync.dart';

enum ProofKind {
  shared('Référence Bitcoin partagée'),
  private('Référence Bitcoin privée'),
  receipt('Reçu externe');

  const ProofKind(this.label);
  final String label;

  KitEvidenceInput get fixture => KitEvidenceInput(
    kind: this == receipt
        ? KitEvidenceKind.externalReference
        : KitEvidenceKind.onChainReference,
    text: this == receipt ? 'Test receipt' : 'a' * 64,
    shareTxid: this == shared,
  );
}

final _euro = Pocket.fiat(Currency.eur);

Future<(GroupWorkspace, GroupId, SuggestedTransfer, PendingRepayment)> _failed(
  ProofKind kind,
  KitBrightness theme, {
  bool registerTeardown = true,
}) async {
  var fail = false;
  final secrets = InMemorySecretsStore();
  final stored = MemoryLedgerStore(
    persist: (_) async {
      if (fail) throw StateError('Test: write unavailable');
    },
  );
  final clock = DateTime.utc(2026, 6, 13, 12);
  final workspace = GroupWorkspace(
    ledger: stored,
    secrets: secrets,
    keys: BagatelleKeyManager(secrets),
    syncStore: SyncStore.memory(),
    clock: () => clock,
    historicalQuote: (_, _) async => null,
    spotQuote: (_) async => demoRate(Currency.eur, clock, spot: true),
    inviteBase: Uri.https('example.invalid'),
  );
  if (registerTeardown) addTearDown(() => _close(workspace));
  final group = await workspace.create(
    title: 'Séjour Lisbonne',
    members: [(name: 'Camille', weight: 1), (name: 'Nadia', weight: 1)],
    currency: Currency.eur,
    policy: AccountingPolicy.twoPocketFiatPreserved,
  );
  await workspace.saveUiPreferences(
    brightness: theme.name,
    bitcoinUnit: 'sats',
  );
  await workspace.append(
    group,
    ExpenseAdded(
      kind: ExpenseKind.expense,
      pocket: _euro,
      amount: BigInt.from(7950),
      payerId: MemberId('m0'),
      participants: [ExpenseShareSpec(memberId: MemberId('m1'))],
      occurredAtUtcMinute: workspace.nowMinute,
    ),
  );
  final projection = await workspace.project(group);
  final transfer = workspace.transfers(projection, _euro).single;
  final form = SettlementCubit(workspace, group);
  try {
    expect(
      await form.record(
        transfer,
        BigInt.from(2000),
        kind.fixture,
        pending: true,
      ),
      isTrue,
    );
  } finally {
    await form.close();
  }
  final draft = workspace.pendingRepayment.active!;
  expect(
    draft.record.evidence != null || draft.privateReference != null,
    isTrue,
  );
  fail = true;
  expect(await workspace.pendingRepayment.flush(), isFalse);
  fail = false;
  expect(draft.status, PendingRepaymentStatus.failed);
  return (workspace, group, transfer, draft);
}

Future<void> _close(GroupWorkspace workspace) async {
  await workspace.dispose();
  await workspace.ledger.close();
  await workspace.syncStore.close();
  workspace.secrets.close();
}

Future<void> _capture(String name) async {
  const root = String.fromEnvironment('UX_CAPTURE_ROOT');
  if (root.isEmpty) return;
  final boundary = find.byKey(const ValueKey('capture'));
  final image =
      (boundary.evaluate().single.renderObject! as RenderRepaintBoundary)
          .toImageSync(pixelRatio: 3);
  try {
    await expectLater(image, matchesGoldenFile('$root/$name.png'));
  } finally {
    image.dispose();
  }
}

void _viewport(WidgetTester tester) {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = const Size(1170, 2532);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

Future<void> _until(WidgetTester tester, Finder target) async {
  for (var i = 0; i < 100 && target.evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 16));
    await tester.runAsync(
      () async => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
  }
  expect(target, findsOneWidget);
  await tester.pumpAndSettle();
}

Widget _app(Widget child, {double scale = 1}) => MaterialApp(
  locale: const Locale('fr'),
  localizationsDelegates: BagatelleLocalizations.localizationsDelegates,
  supportedLocales: BagatelleLocalizations.supportedLocales,
  builder: (context, child) => RepaintBoundary(
    key: const ValueKey('capture'),
    child: MediaQuery(
      data: MediaQuery.of(context).copyWith(
        disableAnimations: true,
        textScaler: TextScaler.linear(scale),
        padding: const EdgeInsets.only(top: 44, bottom: 34),
        viewPadding: const EdgeInsets.only(top: 44, bottom: 34),
      ),
      child: child!,
    ),
  ),
  home: child,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader('packages/kit/GolosText')
          ..addFont(rootBundle.load('packages/kit/assets/fonts/GolosText.ttf')))
        .load();
  });
  for (final kind in ProofKind.values) {
    for (final methodChanged in [false, true]) {
      test(
        'baseline RED: ${kind.name}, changing ${methodChanged ? 'method' : 'amount'} needs proof approval',
        () async {
          final (workspace, group, transfer, draft) = await _failed(
            kind,
            KitBrightness.oled,
          );
          final review = SettlementCubit(workspace, group, replacing: draft);
          addTearDown(review.close);
          if (methodChanged) await review.convert(true, _euro);
          final result = await review.record(
            transfer,
            methodChanged ? BigInt.from(2000) : BigInt.from(2500),
            null,
            pending: true,
            replacing: draft,
          );
          final active = workspace.pendingRepayment.active;
          final reused =
              result &&
              active != null &&
              (identical(active.opening, draft.opening) &&
                      draft.opening != null ||
                  active.privateReference != null &&
                      active.privateReference == draft.privateReference);
          expect(
            reused,
            isFalse,
            reason: 'No explicit decision was made about the existing proof.',
          );
          expect(result, isFalse);
          expect(active, same(draft));
        },
      );
    }
  }

  testWidgets(
    'previous proof is private; choosing is required and removing stages no proof',
    (tester) async {
      _viewport(tester);
      final (workspace, group, _, _) = (await tester.runAsync(
        () => _failed(
          ProofKind.shared,
          KitBrightness.oled,
          registerTeardown: false,
        ),
      ))!;
      try {
        await tester.pumpWidget(
          _app(
            GroupScreen(
              workspace: workspace,
              initialGroup: group,
              io: GroupIo(),
            ),
          ),
        );
        await _until(tester, find.text('Séjour Lisbonne'));
        final review = find.text('Vérifier le remboursement').hitTestable();
        await _until(tester, review);
        await tester.tap(review);
        await _until(tester, find.byType(KitSettlementRecordSheet));
        final submit = find.widgetWithText(
          KitTextControl,
          'Enregistrer le remboursement',
        );
        expect(tester.widget<KitTextControl>(submit).onTap, isNull);
        expect(
          find.text('Choisis quoi faire du justificatif précédent.'),
          findsOneWidget,
        );
        final summary = find.text(
          'Justificatif précédent : Référence Bitcoin partagée',
        );
        expect(summary, findsOneWidget);
        expect(find.textContaining('a' * 64), findsNothing);
        final proofScroll = find
            .descendant(
              of: find.byType(KitSettlementRecordSheet),
              matching: find.byType(Scrollable),
            )
            .first;
        Future<void> choose(String label) async {
          final action = find.text(label);
          await tester.scrollUntilVisible(action, 100, scrollable: proofScroll);
          await tester.ensureVisible(action);
          await tester.pumpAndSettle();
          await tester.tap(action);
          await tester.pumpAndSettle();
        }

        await _capture('k2-actual-choice-oled-1');
        await choose('Garder');
        expect(tester.widget<KitTextControl>(submit).onTap, isNotNull);
        expect(
          find.text('Justificatif conservé : Référence Bitcoin partagée'),
          findsOneWidget,
        );
        await _capture('k2-actual-keep-oled-1');
        final amount = find.byKey(const ValueKey('kit-repayment-amount'));
        await tester.ensureVisible(amount);
        await tester.enterText(
          find.descendant(of: amount, matching: find.byType(EditableText)),
          '21,00',
        );
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(tester.widget<KitTextControl>(submit).onTap, isNull);
        await choose('Remplacer');
        expect(tester.widget<KitTextControl>(submit).onTap, isNull);
        expect(
          find.text('Saisis un nouveau justificatif valide.'),
          findsOneWidget,
        );
        await _capture('k2-actual-replace-oled-1');
        const checked = 'Hash de paiement : référence non vérifiée.';
        final form = find.byType(KitSettlementRecordSheet);
        void inspect() =>
            tester.widget<KitSettlementRecordSheet>(form).onEvidenceChanged!(
              KitEvidenceInput(kind: KitEvidenceKind.lightning, text: 'b' * 64),
            );
        inspect();
        await tester.pumpAndSettle();
        expect(find.text(checked), findsOneWidget);
        await choose('Retirer');
        expect(find.text(checked), findsNothing);
        expect(
          tester.widget<KitSettlementRecordSheet>(form).expectedPaymentHashHex,
          isNull,
        );
        expect(tester.widget<KitTextControl>(submit).onTap, isNotNull);
        await choose('Remplacer');
        inspect();
        await tester.pumpAndSettle();
        expect(find.text(checked), findsOneWidget);
        await tester.ensureVisible(amount);
        await tester.enterText(
          find.descendant(of: amount, matching: find.byType(EditableText)),
          '22,00',
        );
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(find.text(checked), findsNothing);
        expect(
          tester.widget<KitSettlementRecordSheet>(form).expectedPaymentHashHex,
          isNull,
        );
        expect(tester.widget<KitTextControl>(submit).onTap, isNull);
        await choose('Retirer');
        await _capture('k2-actual-remove-oled-1');
        await tester.tap(submit);
        await _until(
          tester,
          find.text('Annuler l’enregistrement').hitTestable(),
        );
        final active = workspace.pendingRepayment.active!;
        expect(active.hasProof, isFalse);
        expect((await workspace.project(group)).settlements, isEmpty);
        expect(workspace.pendingRepayment.undo(active), isTrue);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        var closed = false;
        final closing = _close(workspace).whenComplete(() => closed = true);
        for (var frame = 0; frame < 100 && !closed; frame++) {
          await tester.pump();
          await tester.runAsync(
            () async => Future<void>.delayed(const Duration(milliseconds: 5)),
          );
        }
        expect(closed, isTrue);
        await closing;
      }
    },
  );
}
