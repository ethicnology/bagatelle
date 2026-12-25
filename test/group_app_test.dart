import 'dart:typed_data';

import 'package:bagatelle/bootstrap.dart';
import 'package:bagatelle/navigation.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group/group.dart';
import 'package:kit/kit.dart';
import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:sync/sync.dart';

// Public BOLT #11 coffee receipt (CC BY 4.0, lightning/bolts #11 examples).
const _invoice =
    'lnbc2500u1pvjluezsp5zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zygs'
    'pp5qqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqypqdq5xysxxatsyp3k7e'
    'nxv4jsxqzpu9qrsgquk0rl77nj30yxdy8j9vdx85fkpmdla2087ne0xh8nhedh8w27kyke0l'
    'p53ut353s06fv3qfegext0eh0ymjpf39tuven09sam30g4vgpfna3rh';

class _Io extends GroupIo {
  String? clipboard = _invoice;
  bool clipboardDenied = false;
  Uint8List? backup;
  String? shared;
  @override
  Future<String?> readClipboard() async {
    if (clipboardDenied) throw StateError('Clipboard unavailable');
    return clipboard;
  }

  @override
  Future<void> copy(String text) async => clipboard = text;
  @override
  Future<bool> saveBackup(Uint8List bytes, Rect? origin) async {
    backup = bytes;
    return true;
  }

  @override
  Future<Uint8List?> openBackup() async => backup;
  @override
  Future<void> share(String text, Rect? origin) async => shared = text;
}

Future<void> _awaitWidget(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 100; i++) {
    await tester.pump(const Duration(milliseconds: 45));
    if (finder.evaluate().isNotEmpty) {
      await tester.pumpAndSettle();
      return;
    }
    await tester.runAsync(
      () async => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
  }
  expect(finder, findsWidgets);
}

Future<void> _awaitDismissal(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 100; i++) {
    await tester.pump(const Duration(milliseconds: 45));
    if (finder.evaluate().isEmpty) {
      await tester.pumpAndSettle();
      return;
    }
    await tester.runAsync(
      () async => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
  }
  expect(finder, findsNothing);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await _awaitWidget(tester, finder);
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
  await tester.runAsync(() async => tester.tap(finder.first));
  await tester.pumpAndSettle();
}

Future<void> _close(WidgetTester tester, AppDependencies dependencies) async {
  var finished = false;
  final disposed = dependencies.dispose().whenComplete(() => finished = true);
  for (var i = 0; i < 100 && !finished; i++) {
    await tester.pump();
    await tester.runAsync(
      () async => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
  }
  expect(finished, isTrue, reason: 'App dependencies finish closing');
  await disposed;
}

void main() {
  testWidgets('demo exits through its action, Escape, and system back', (
    tester,
  ) async {
    final deps = (await tester.runAsync(
      () => AppDependencies.open(inMemory: true),
    ))!;
    final home = find.text('Découvrir le séjour Lisbonne');
    final exit = find.text('← Quitter la démo');
    try {
      await tester.pumpWidget(
        BagatelleApp(initialRoute: '/prototype', dependencies: deps),
      );
      await _tap(tester, exit);
      await _tap(tester, home);
      await _awaitWidget(tester, exit);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _tap(tester, home);
      await _awaitWidget(tester, exit);
      await tester.binding.handlePopRoute();
      await _awaitWidget(tester, home);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await _close(tester, deps);
    }
  });

  testWidgets('denied clipboard offers a manual invitation field', (
    tester,
  ) async {
    final deps = (await tester.runAsync(
      () => AppDependencies.open(inMemory: true),
    ))!;
    final io = _Io()..clipboardDenied = true;
    try {
      await tester.pumpWidget(BagatelleApp(dependencies: deps, io: io));
      await _tap(tester, find.text('Rejoindre avec une invitation'));
      await _tap(tester, find.text('Coller'));
      await _awaitWidget(tester, find.text('Coller manuellement'));
      await tester.enterText(
        find.byType(EditableText).last,
        '#bagatelle=v1.invalid',
      );
      await _tap(tester, find.text('Utiliser'));
      await _tap(tester, find.text('Rejoindre'));
      await _awaitWidget(
        tester,
        find.text('Invitation invalide ou incompatible avec cet espace.'),
      );
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await _close(tester, deps);
    }
  });

  testWidgets('a partial settlement still leaves €3 owed after voiding', (
    tester,
  ) async {
    final deps = (await tester.runAsync(
      () => AppDependencies.open(inMemory: true, spotQuote: (_) async => null),
    ))!;
    try {
      await tester.runAsync(() async {
        final workspace = deps.workspace;
        final group = await workspace.create(
          title: 'Soldes après annulation',
          members: [(name: 'Alice', weight: 1), (name: 'Bob', weight: 1)],
          currency: Currency.eur,
          policy: AccountingPolicy.twoPocketFiatPreserved,
        );
        final alice = MemberId('m0');
        final bob = MemberId('m1');
        final pocket = Pocket.fiat(Currency.eur);
        final expense = await workspace.append(
          group,
          ExpenseAdded(
            kind: ExpenseKind.expense,
            pocket: pocket,
            amount: BigInt.from(1200),
            payerId: alice,
            participants: [
              ExpenseShareSpec(memberId: alice, weight: 1),
              ExpenseShareSpec(memberId: bob, weight: 1),
            ],
            occurredAtUtcMinute: workspace.nowMinute,
          ),
        );
        await workspace.append(
          group,
          SettlementRecorded(
            settlementId: '0123456789abcdef0123456789abcdef',
            payerId: bob,
            payeeId: alice,
            pocket: pocket,
            amountDischarged: BigInt.from(300),
          ),
        );
        await workspace.append(group, OpVoided(targetOpId: expense.opId));
      });
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(BagatelleApp(dependencies: deps));
      await _tap(tester, find.text('Soldes après annulation'));
      await _tap(tester, find.text('Soldes'));
      expect(find.text('Rien à régler'), findsNothing);
      final transfer = tester.widget<KitSettlementActionCard>(
        find.byType(KitSettlementActionCard),
      );
      expect(
        (transfer.from, transfer.to, transfer.amount.raw),
        ('Alice', 'Bob', '3,00'),
      );
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await _close(tester, deps);
    }
  });

  testWidgets(
    'prototype uses the real two-pocket screens at mobile and desktop sizes',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.runAsync(
        () async =>
            tester.pumpWidget(const BagatelleApp(initialRoute: '/prototype')),
      );
      await _awaitWidget(tester, find.text('Appartement · Alfama'));
      expect(find.byType(KitTotemSculpture), findsNothing);
      await _tap(tester, find.text('Soldes'));
      expect(find.byType(KitTotemSculpture), findsOneWidget);
      await tester.binding.setSurfaceSize(const Size(1024, 768));
      await tester.pumpAndSettle();
      expect(find.text('Dépenses'), findsOneWidget);
      expect(find.text('Soldes'), findsOneWidget);
      expect(find.byType(KitTotemSculpture), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('targeted zero-account fragment binds once across remounts', (
    tester,
  ) async {
    final creator = (await tester.runAsync(
      () => AppDependencies.open(inMemory: true),
    ))!;
    final group = (await tester.runAsync(
      () async => creator.workspace.create(
        title: 'Groupe sans compte',
        members: [(name: 'Alice', weight: 1), (name: 'Bob', weight: 2)],
        currency: Currency.eur,
        policy: AccountingPolicy.twoPocketFiatPreserved,
      ),
    ))!;
    final link = (await tester.runAsync(
      () => creator.workspace.inviteLink(group, targetMemberId: MemberId('m1')),
    ))!;
    final joined = (await tester.runAsync(
      () => AppDependencies.open(
        inMemory: true,
        initialFragment: '#${link.fragment}',
        spotQuote: (_) async => null,
      ),
    ))!;
    await tester.runAsync(
      () async => tester.pumpWidget(BagatelleApp(dependencies: joined)),
    );
    try {
      await _awaitWidget(tester, find.text('+ Première dépense'));
      expect((await joined.ledger.listGroups()).single.groupId, group);
      expect(find.text('Choisir ma place'), findsNothing);
      expect(await joined.workspace.currentMember(group), MemberId('m1'));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(
        () async => tester.pumpWidget(BagatelleApp(dependencies: joined)),
      );
      await _awaitWidget(
        tester,
        find.byWidgetPredicate(
          (widget) =>
              widget is Text &&
              {'+ Créer un groupe', '+ Première dépense'}.contains(widget.data),
        ),
      );
      expect(find.text('+ Créer un groupe'), findsOneWidget);
      expect(find.text('+ Première dépense'), findsNothing);
      expect(joined.consumeInitialFragment(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await _close(tester, joined);
      await _close(tester, creator);
    }
  });

  testWidgets('invalid initial fragment is not retried on remount', (
    tester,
  ) async {
    const invalid = 'Invitation invalide ou incompatible avec cet espace.';
    final deps = (await tester.runAsync(
      () => AppDependencies.open(
        inMemory: true,
        initialFragment: '#bagatelle=v1.invalid',
      ),
    ))!;
    try {
      await tester.pumpWidget(BagatelleApp(dependencies: deps));
      await _awaitWidget(tester, find.text(invalid));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(BagatelleApp(dependencies: deps));
      await _awaitWidget(tester, find.text('+ Créer un groupe'));
      expect(find.text(invalid), findsNothing);
      expect(deps.consumeInitialFragment(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await _close(tester, deps);
    }
  });

  testWidgets('invite pass switches exactly one reservation or none', (
    tester,
  ) async {
    final deps = (await tester.runAsync(
      () => AppDependencies.open(inMemory: true, spotQuote: (_) async => null),
    ))!;
    try {
      await tester.runAsync(
        () => deps.workspace.create(
          title: 'Chalet',
          members: [
            (name: 'Alix', weight: 1),
            (name: 'Bao', weight: 1),
            (name: 'Cam', weight: 1),
          ],
          currency: Currency.eur,
          policy: AccountingPolicy.twoPocketFiatPreserved,
        ),
      );
      await tester.pumpWidget(BagatelleApp(dependencies: deps));
      await _tap(tester, find.text('Chalet'));
      await _tap(tester, find.bySemanticsLabel('Menu'));
      await _tap(tester, find.text('Inviter des amis').last);
      await _awaitWidget(tester, find.byType(KitInvitePass));
      expect(find.bySemanticsLabel('Fermer'), findsOneWidget);
      expect(find.bySemanticsLabel('Retour'), findsNothing);

      GroupInvite shown() => InviteFragmentCodec.decode(
        tester
            .widget<KitInvitePass>(find.byType(KitInvitePass))
            .invite
            .link
            .fragment,
      );
      await _awaitWidget(tester, find.byType(KitInvitePass));
      final first = shown();
      expect(first.targetMemberId, MemberId('m1'));
      final firstKey = first.takeSlotClaimSecret32()!;
      await _tap(tester, find.text('Cam'));
      await _awaitWidget(tester, find.byType(KitInvitePass));
      final second = shown();
      expect(second.targetMemberId, MemberId('m2'));
      final secondKey = second.takeSlotClaimSecret32()!;
      expect(Bytes32(firstKey), isNot(Bytes32(secondKey)));
      firstKey.fillRange(0, firstKey.length, 0);
      secondKey.fillRange(0, secondKey.length, 0);
      await _tap(tester, find.text('Nouveau membre'));
      await _awaitWidget(tester, find.byType(KitInvitePass));
      final generic = shown();
      expect(generic.targetMemberId, isNull);
      expect(generic.slotClaimSecret32, isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await _close(tester, deps);
    }
  });

  testWidgets('a lost local binding disables writes and opens recovery', (
    tester,
  ) async {
    final creator = (await tester.runAsync(
      () => AppDependencies.open(inMemory: true),
    ))!;
    final slot = MemberId('m1');
    final group = (await tester.runAsync(
      () => creator.workspace.create(
        title: 'Chalet',
        members: [(name: 'Alix', weight: 1), (name: 'Bao', weight: 1)],
        currency: Currency.eur,
        policy: AccountingPolicy.twoPocketFiatPreserved,
      ),
    ))!;
    final deps = (await tester.runAsync(() async {
      final invitation = await creator.workspace.inviteLink(
        group,
        targetMemberId: slot,
      );
      final arriving = await AppDependencies.open(
        inMemory: true,
        spotQuote: (_) async => null,
      );
      await arriving.workspace.join(invitation.fragment);
      return arriving;
    }))!;
    try {
      await tester.runAsync(
        () async => tester.pumpWidget(BagatelleApp(dependencies: deps)),
      );
      await _tap(tester, find.text('Chalet'));
      await _awaitWidget(tester, find.text('+ Première dépense'));
      await tester.runAsync(() async {
        final last = (await deps.ledger.project(group)).orderedOps.last;
        final key = (await deps.keyManager.getOrCreateMemberAuthorKeypair(
          group,
          slot,
        )).secretKey32;
        try {
          final rotated = LedgerOpCodec.sign(
            groupId: group,
            causalParents: [last.opId],
            hlc: last.hlc.tick(last.hlc.physicalUtcMinute),
            secretKey32: key,
            payload: MemberUpserted(
              member: LedgerMemberSpec(
                id: slot,
                authorXOnlyPubkeyHex: await deps.workspace.memberPublicKey(
                  group,
                  MemberId('m3'),
                ),
              ),
            ),
          );
          await deps.ledger.append(rotated);
        } finally {
          key.fillRange(0, key.length, 0);
        }
        await deps.workspace
            .synchronize(group)
            .timeout(const Duration(seconds: 4));
      });
      await _tap(
        tester,
        find.text('Place déjà réclamée — choisir ou demander une place'),
      );
      await _awaitWidget(tester, find.text('Qui es-tu ?'));
      expect(find.byType(KitKineticKeypadSheet), findsNothing);
      expect(find.text('Qui es-tu ?'), findsOneWidget);
      expect(find.text('Bao'), findsNothing);
      expect(find.text('Demander une nouvelle place'), findsOneWidget);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await _close(tester, deps);
      await _close(tester, creator);
    }
  });

  testWidgets(
    'creates a group, records both pockets, requests, pays, redacts and merges',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final deps = (await tester.runAsync(
        () => AppDependencies.open(
          inMemory: true,
          spotQuote: (_) async => null,
          historicalQuote: (_, _) async => null,
        ),
      ))!;
      final io = _Io();
      await tester.runAsync(
        () async => tester.pumpWidget(BagatelleApp(dependencies: deps, io: io)),
      );
      await _tap(tester, find.text('+ Créer un groupe'));
      expect(find.bySemanticsLabel('Fermer'), findsOneWidget);
      expect(find.bySemanticsLabel('Retour'), findsNothing);
      await tester.enterText(find.byType(EditableText), 'Auberge');
      await _tap(tester, find.text('Continuer'));
      await tester.enterText(find.byType(EditableText).at(0), 'Alex');
      await tester.enterText(find.byType(EditableText).at(1), 'Sam');
      await _tap(tester, find.text('Continuer'));
      await _tap(tester, find.text('Créer le groupe'));
      await _tap(tester, find.text('+ Première dépense'));
      expect(find.bySemanticsLabel('Fermer'), findsOneWidget);
      expect(find.text('×'), findsOneWidget);
      expect(find.bySemanticsLabel('Retour'), findsNothing);
      expect(find.text('Nouvelle dépense'), findsOneWidget);
      expect(find.byType(KitKineticAmount), findsOneWidget);
      expect(find.text('Coller BOLT11'), findsNothing);
      await tester.enterText(find.byType(EditableText).first, 'Train');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await _tap(tester, find.text('2'));
      await _tap(tester, find.text('4'));
      await _tap(tester, find.text('Ajouter'));
      await _awaitDismissal(tester, find.byType(KitKineticKeypadSheet));
      await _awaitWidget(tester, find.text('Train'));
      final group = (await deps.ledger.listGroups()).single.groupId;
      await _tap(tester, find.bySemanticsLabel('Ajouter une dépense'));
      await _tap(tester, find.textContaining('Pour tous ›'));
      expect(find.text('Options & Répartition'), findsOneWidget);
      expect(find.bySemanticsLabel('Retour'), findsOneWidget);
      expect(find.text('‹'), findsOneWidget);
      expect(find.bySemanticsLabel('Fermer'), findsNothing);
      expect(find.text('Ajouter'), findsNothing);
      await _tap(tester, find.text('Coller BOLT11'));
      await _tap(tester, find.bySemanticsLabel('Retour'));
      await _awaitWidget(
        tester,
        find.text('Facture expirée : reçu historique uniquement.'),
      );
      expect(find.bySemanticsLabel('Fermer'), findsOneWidget);
      expect(find.text('Coller BOLT11'), findsNothing);
      await _tap(tester, find.text('Ajouter'));
      await _awaitDismissal(tester, find.byType(KitKineticKeypadSheet));
      await _awaitWidget(tester, find.text('1 cup coffee'));
      final before = (await deps.ledger.project(group)).netBalancesByPocket;
      await _tap(tester, find.text('Soldes'));
      await _tap(
        tester,
        find.bySemanticsLabel(RegExp(r'Alex.*euros.*Pourquoi')).first,
      );
      await _awaitWidget(tester, find.text('Pourquoi ce montant ?'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Demander'));
      await _awaitWidget(
        tester,
        find.text('Demande enregistrée · les soldes n’ont pas changé.'),
      );
      expect((await deps.ledger.project(group)).netBalancesByPocket, before);
      final fiatTransfer = find.byWidgetPredicate(
        (widget) =>
            widget is KitSettlementActionCard &&
            widget.amount.pocket.code == 'EUR',
      );
      Finder fiatAction(String label) =>
          find.descendant(of: fiatTransfer, matching: find.text(label));
      expect(fiatAction("J'ai payé"), findsNothing);
      await _tap(tester, fiatAction("J'ai reçu"));
      expect(find.bySemanticsLabel('Fermer'), findsOneWidget);
      expect(find.bySemanticsLabel('Retour'), findsNothing);
      final recordSheet = find.byType(KitSettlementRecordSheet);
      Finder recordAction(String label) =>
          find.descendant(of: recordSheet, matching: find.text(label));
      expect(recordAction("J'ai reçu"), findsNWidgets(2));
      expect(recordAction("J'ai payé"), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      final counterparty = (await tester.runAsync(() async {
        final link = await deps.workspace.inviteLink(
          group,
          targetMemberId: MemberId('m1'),
        );
        final peer = await AppDependencies.open(
          inMemory: true,
          initialFragment: link.fragment,
          spotQuote: (_) async => null,
        );
        final entries = await deps.ledger.readOps(group);
        await peer.ledger.merge(entries.map((row) => row.entry));
        return peer;
      }))!;
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(
        () async =>
            tester.pumpWidget(BagatelleApp(dependencies: counterparty, io: io)),
      );
      await _tap(tester, find.text('Soldes'));
      await _tap(tester, fiatAction("J'ai payé"));
      expect(recordAction("J'ai payé"), findsNWidgets(2));
      expect(recordAction("J'ai reçu"), findsNothing);
      await _tap(tester, find.text('Joindre une preuve'));
      final preimage = Uint8List.fromList(List.filled(32, 23));
      final proof = find.byType(EditableText).last;
      await tester.enterText(proof, encodeLowerHex(preimage));
      await _awaitWidget(tester, find.text('Préimage'));
      expect(find.text('Préimage vérifiée'), findsNothing);
      await tester.enterText(proof, Bytes32.sha256(preimage).toHex());
      await _tap(tester, find.text('Hash de paiement'));
      await tester.enterText(proof, encodeLowerHex(preimage));
      await _awaitWidget(tester, find.text('Préimage vérifiée'));
      await _awaitWidget(tester, find.text('Préimage conforme à la facture'));
      await _tap(tester, recordAction("J'ai payé").last);
      await _awaitDismissal(tester, recordSheet);
      await _awaitWidget(
        tester,
        find.textContaining('Préimage conforme à la facture'),
      );
      final after = await counterparty.ledger.project(group);
      expect(
        after.settlements.values.single.verificationStatus,
        VerificationStatus.preimageVerified,
      );
      final rows = await counterparty.ledger.readOps(group);
      await tester.runAsync(
        () => deps.ledger.merge(rows.map((row) => row.entry)),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await _close(tester, counterparty);
      await tester.pumpWidget(BagatelleApp(dependencies: deps, io: io));
      await _tap(tester, find.text('Auberge'));
      await _tap(tester, find.bySemanticsLabel('Menu'));
      await _tap(tester, find.text('Exporter .bagatelle'));
      await _awaitWidget(tester, find.text('Sauvegarde .bagatelle exportée.'));
      expect(io.backup, isNotNull);
      await _tap(tester, find.text('Dépenses'));
      await _tap(tester, find.bySemanticsLabel('euros').first);
      await _tap(tester, find.text('Train'));
      await _tap(tester, find.text('Annuler la dépense'));
      await _tap(tester, find.bySemanticsLabel('Menu'));
      await _tap(tester, find.text('Importer .bagatelle'));
      await _awaitWidget(tester, find.text('Sauvegarde fusionnée.'));
      final journal = await deps.ledger.readOps(group);
      final fiat = journal.firstWhere(
        (row) =>
            row.op.payload is ExpenseAdded &&
            (row.op.payload as ExpenseAdded).pocket != Pocket.sats,
      );
      expect(fiat.openings, isEmpty);
      expect(
        (await deps.ledger.project(group)).voidedOpIds,
        contains(fiat.op.opId),
      );
      await _tap(tester, find.bySemanticsLabel('Menu'));
      await _tap(tester, find.text('Inviter des amis').last);
      await _awaitWidget(tester, find.byType(KitQrCode));
      final pass = tester.widget<KitInvitePass>(find.byType(KitInvitePass));
      expect(pass.invite.link.fragment, startsWith('bagatelle=v1.'));
      expect(pass.summary, isNot(contains(pass.invite.link.fragment)));
      await _tap(tester, find.text('Partager le résumé'));
      expect(io.shared, pass.summary);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await _tap(tester, find.bySemanticsLabel('Menu'));
      await _tap(tester, find.text('Relais'));
      await _awaitWidget(tester, find.text('Relais Nostr'));
      expect(find.bySemanticsLabel('Fermer'), findsOneWidget);
      expect(find.bySemanticsLabel('Retour'), findsNothing);
      await _tap(tester, find.bySemanticsLabel('Fermer'));
      await _tap(tester, find.bySemanticsLabel('Menu'));
      await _tap(tester, find.text('Activer Bauhaus Paper'));
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is ColoredBox && widget.color == const Color(0xFFF4F1E8),
        ),
        findsWidgets,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await _close(tester, deps);
    },
  );
}
