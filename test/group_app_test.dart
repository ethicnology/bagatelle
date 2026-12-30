import 'dart:async';
import 'dart:typed_data';

import 'package:bagatelle/bootstrap.dart';
import 'package:bagatelle/navigation.dart';
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart'
    show
        LogicalKeyboardKey,
        MethodCall,
        MethodChannel,
        PlatformException,
        StandardMethodCodec,
        SystemChannels;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group/group.dart';
import 'package:kit/kit.dart';
import 'package:ledger/ledger.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';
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
  BackupSaveOutcome backupOutcome = BackupSaveOutcome.confirmedSaved;
  String? shared;
  @override
  Future<String?> readClipboard() async {
    if (clipboardDenied) throw StateError('Clipboard unavailable');
    return clipboard;
  }

  @override
  Future<void> copy(String text) async => clipboard = text;
  @override
  Future<BackupSaveOutcome> saveBackup(
    Uint8List bytes,
    Rect? origin, {
    String name = 'group.bagatelle',
  }) async {
    backup = bytes;
    return backupOutcome;
  }

  @override
  Future<Uint8List?> openBackup() async => backup;
  @override
  Future<void> share(String text, Rect? origin) async => shared = text;
}

class _TestPersistentSecrets extends SecretsStore {
  final _store = InMemorySecretsStore();

  @override
  bool get isPersistent => true;
  @override
  Future<Uint8List?> read(String key) => _store.read(key);
  @override
  Future<void> write(String key, Uint8List value) => _store.write(key, value);
  @override
  Future<bool> writeIfAbsent(String key, Uint8List value) =>
      _store.writeIfAbsent(key, value);
  @override
  Future<void> delete(String key) => _store.delete(key);
  @override
  void close() => _store.close();
}

final class _UnreadableGroupLedger implements GroupLedgerStore {
  final _store = MemoryLedgerStore();
  GroupId? unreadable;

  @override
  String get instanceUuid => _store.instanceUuid;
  @override
  Future<void> close() => _store.close();
  @override
  Future<void> saveLocalGroup(LocalLedgerGroup group) =>
      _store.saveLocalGroup(group);
  @override
  Future<LocalLedgerGroup?> readLocalGroup(GroupId id) =>
      _store.readLocalGroup(id);
  @override
  Future<List<LocalLedgerGroup>> listGroups() => _store.listGroups();
  @override
  Future<void> merge(Iterable<LedgerOpEntry> entries) => _store.merge(entries);
  @override
  Future<void> mergeWithLocalGroup(
    Iterable<LedgerOpEntry> entries,
    GroupId group,
    LocalLedgerGroup Function(LocalLedgerGroup?) update,
  ) => _store.mergeWithLocalGroup(entries, group, update);
  @override
  Future<List<StoredLedgerOp>> readOps(
    GroupId groupId, {
    int afterLocalSeq = 0,
    int? limit,
  }) async {
    if (groupId == unreadable) throw StateError('Unreadable fixture journal');
    return _store.readOps(groupId, afterLocalSeq: afterLocalSeq, limit: limit);
  }

  @override
  Future<GroupProjection> project(GroupId id) async {
    if (id == unreadable) throw StateError('Unreadable fixture journal');
    return _store.project(id);
  }

  @override
  Future<void> append(
    SignedLedgerOp op, {
    Map<CommitmentFieldId, FieldOpening> openings = const {},
    LedgerAppendValidator? validate,
  }) => _store.append(op, openings: openings, validate: validate);
}

Future<void> _awaitWidget(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 200; i++) {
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

Future<void> _tapInSheet(WidgetTester tester, String text) async {
  final list = find.byType(ListView).last;
  await tester.scrollUntilVisible(
    find.descendant(of: list, matching: find.text(text)),
    120,
    scrollable: find.descendant(of: list, matching: find.byType(Scrollable)),
  );
  await _tap(tester, find.descendant(of: list, matching: find.text(text)));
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

Future<void> _checkCreation(WidgetTester tester, AppDependencies deps) async {
  tester.view.padding = const FakeViewPadding(bottom: 48);
  tester.view.viewPadding = const FakeViewPadding(bottom: 48);
  addTearDown(tester.view.reset);
  try {
    await tester.pumpWidget(
      BagatelleApp(initialLocale: const Locale('fr'), dependencies: deps),
    );
    await _tap(tester, find.text('+ Créer un groupe'));
    final currency = find.bySemanticsLabel('Devise de départ. EUR');
    await _tap(tester, currency);
    expect(find.bySemanticsLabel('CRC'), findsOneWidget);
    final satsOption = find.bySemanticsLabel('sats');
    expect(
      find.descendant(of: satsOption, matching: find.byType(KitSatoshiGlyph)),
      findsOneWidget,
    );
    expect(find.byType(KitBitcoinGlyph), findsNothing);
    final name = find.widgetWithText(KitTextInput, 'Ton prénom');
    expect(tester.widget<KitTextInput>(name).outlined, isTrue);
    final memberOutline = find.byKey(
      const ValueKey('new-group-member-outline'),
    );
    final decoration =
        tester.widget<DecoratedBox>(memberOutline).decoration as BoxDecoration;
    expect(
      decoration.border,
      Border.all(color: const KitColors(KitBrightness.oled).hairline),
    );
    await _tap(tester, satsOption);
    expect(find.bySemanticsLabel('Devise de départ. sats'), findsOneWidget);
    expect(find.textContaining('sats sats', findRichText: true), findsNothing);
    Finder input(String label) => find.byWidgetPredicate(
      (widget) => widget is KitTextInput && widget.label == label,
    );
    for (final (label, value) in [
      ('Par ex : Week-end Lyon', 'Auberge'),
      ('Ton prénom', 'Alex'),
    ]) {
      await _tap(tester, input(label));
      await tester.enterText(input(label), value);
      expect(tester.widget<KitTextInput>(input(label)).controller.text, value);
    }
    await _tap(tester, memberOutline);
    await tester.enterText(memberOutline, 'Sam');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(
      tester.widget<KitTextInput>(input('Ton prénom')).controller.text,
      'Alex',
    );
    expect(find.text('Sam'), findsOneWidget);
    expect(find.bySemanticsLabel('Retirer Sam'), findsOneWidget);
    expect(
      tester
          .widget<KitTextInput>(input('Par ex : Week-end Lyon'))
          .controller
          .text,
      'Auberge',
    );
    expect(find.text('Nouveau groupe'), findsOneWidget);
    final button = find.ancestor(
      of: find.text('Créer le groupe'),
      matching: find.byType(KitTextControl),
    );
    expect(tester.getBottomRight(button).dy, 844 - 48);
    expect(MediaQuery.paddingOf(tester.element(button)).bottom, 0);
    await _tap(tester, find.text('Créer le groupe'), settle: false);
    await _awaitWidget(tester, find.text('+ Première dépense'));
    final group = (await deps.ledger.listGroups()).single.groupId;
    final members = (await deps.ledger.project(group)).members;
    expect(members[MemberId('m0')]?.authorXOnlyPubkeyHex, isNotNull);
    expect(members[MemberId('m1')]?.authorXOnlyPubkeyHex, isNull);
    expect(members[MemberId('m1')]?.claimXOnlyPubkeyHex, isNull);
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    await _close(tester, deps);
  }
}

void main() {
  testWidgets(
    'Android system bars follow the visible theme, including sheets',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
      final messenger = tester.binding.defaultBinaryMessenger;
      final styles = <Map<Object?, Object?>>[];
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'SystemChrome.setSystemUIOverlayStyle') {
          styles.add(call.arguments as Map<Object?, Object?>);
        }
        return null;
      });
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        tester.view.reset();
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      });
      void expectIcons(String brightness) {
        expect(styles, isNotEmpty);
        expect(
          styles.last['statusBarIconBrightness'],
          'Brightness.$brightness',
        );
        expect(
          styles.last['systemNavigationBarIconBrightness'],
          'Brightness.$brightness',
        );
      }

      await tester.pumpWidget(
        BagatelleApp(openPersistent: () => Completer<AppDependencies>().future),
      );
      await tester.pump();
      expectIcons('light');
      await tester.pumpWidget(const SizedBox.shrink());

      await tester.runAsync(
        () async => tester.pumpWidget(
          const BagatelleApp(
            initialLocale: Locale('fr'),
            initialRoute: '/prototype',
          ),
        ),
      );
      await _awaitWidget(tester, find.byType(KitStaySummaryStrip));
      expectIcons('light');
      await _tap(tester, find.bySemanticsLabel('Menu'));
      expectIcons('light');
      final appearance = find.widgetWithText(KitSummaryRow, 'Apparence');
      await _tap(tester, appearance);
      expect(find.text('Bauhaus Paper'), findsOneWidget);
      expectIcons('dark');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expectIcons('dark');
      await _tap(tester, find.bySemanticsLabel('Menu'));
      expectIcons('dark');
      await _tap(tester, appearance);
      expectIcons('light');
    },
  );

  testWidgets(
    'an unconfirmed backup handoff explains how to verify the save without '
    'advancing durability',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final (workspace, group) = (await tester.runAsync(() async {
        final secrets = _TestPersistentSecrets();
        final workspace = GroupWorkspace(
          ledger: MemoryLedgerStore(),
          secrets: secrets,
          keys: BagatelleKeyManager(secrets),
          syncStore: SyncStore.memory(),
          historicalQuote: (_, _) async => null,
          spotQuote: (_) async => null,
          inviteBase: Uri.parse('bagatelle://invite'),
        );
        final group = await workspace.create(
          title: 'Week-end',
          members: [(name: 'Alex', weight: 1), (name: 'Sam', weight: 1)],
          currency: Currency.eur,
          policy: AccountingPolicy.twoPocketFiatPreserved,
        );
        return (workspace, group);
      }))!;
      final io = _Io()..backupOutcome = BackupSaveOutcome.handedOffUnconfirmed;
      try {
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('fr'),
            localizationsDelegates:
                BagatelleLocalizations.localizationsDelegates,
            supportedLocales: BagatelleLocalizations.supportedLocales,
            home: GroupScreen(
              workspace: workspace,
              initialGroup: group,
              io: io,
            ),
          ),
        );
        Future<void> export() async {
          await _tap(tester, find.bySemanticsLabel('Menu'));
          await tester.drag(find.byType(ListView).last, const Offset(0, -300));
          await tester.pumpAndSettle();
          await _tap(tester, find.text('Exporter .bagatelle'));
        }

        Future<void> expectDurability(DurabilityState expected) async {
          DurabilityState? observed;
          final reading = workspace.durability(group).then((state) {
            observed = state;
          });
          for (var i = 0; i < 100 && observed == null; i++) {
            await tester.pump();
            await tester.runAsync(
              () async => Future<void>.delayed(const Duration(milliseconds: 5)),
            );
          }
          expect(observed, expected);
          await reading;
        }

        final handedOff = find.text(
          'Sauvegarde transmise — vérifie que le fichier est bien enregistré.',
        );
        final confirmed = find.text('Sauvegarde .bagatelle exportée.');
        await export();
        await _awaitWidget(tester, handedOff);
        expect(io.backup, isNotNull);
        expect(confirmed, findsNothing);
        await expectDurability(DurabilityState.savedLocally);

        io.backupOutcome = BackupSaveOutcome.confirmedSaved;
        await export();
        await _awaitWidget(tester, confirmed);
        await expectDurability(DurabilityState.backupExported);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        Future<void> dispose() async {
          await workspace.dispose();
          await workspace.syncStore.close();
          await workspace.ledger.close();
          workspace.secrets.close();
        }

        var closed = false;
        final disposing = dispose().whenComplete(() => closed = true);
        for (var i = 0; i < 100 && !closed; i++) {
          await tester.pump();
          await tester.runAsync(
            () async => Future<void>.delayed(const Duration(milliseconds: 5)),
          );
        }
        expect(closed, isTrue);
        await disposing;
      }
    },
  );

  testWidgets('a Keystore PlatformException offers a temporary session', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      BagatelleApp(
        initialLocale: const Locale('fr'),
        openPersistent: () async {
          attempts++;
          throw PlatformException(code: 'UnrecoverableKeyException');
        },
      ),
    );
    final retry = find.text('Continuer en session temporaire');
    await _awaitWidget(tester, retry);
    expect(
      find.text('Impossible d’ouvrir l’espace Bagatelle.'),
      findsOneWidget,
    );
    await _tap(tester, retry);
    await _awaitWidget(tester, find.text('+ Créer un groupe'));
    expect(attempts, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('one-screen creation keeps a fixed CTA and creates open seats', (
    tester,
  ) async {
    final deps = (await tester.runAsync(
      () => AppDependencies.open(inMemory: true),
    ))!;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    return _checkCreation(tester, deps);
  });

  testWidgets('expense sheet closes before a slow quote finalizes the rate', (
    tester,
  ) async {
    final quote = Completer<RateSnapshot?>();
    var lookups = 0;
    final now = DateTime.utc(2026, 12, 25);
    final deps = (await tester.runAsync(
      () => AppDependencies.open(
        inMemory: true,
        clock: () => now,
        historicalQuote: (_, _) {
          lookups++;
          return quote.future;
        },
        spotQuote: (_) async => null,
      ),
    ))!;
    try {
      final group = (await tester.runAsync(
        () => deps.workspace.create(
          title: 'Voyage',
          members: [(name: 'Alice', weight: 1), (name: 'Bob', weight: 1)],
          currency: Currency.eur,
          policy: AccountingPolicy.satsStandardAtT0,
        ),
      ))!;
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        BagatelleApp(initialLocale: const Locale('fr'), dependencies: deps),
      );
      await _tap(tester, find.text('Voyage'));
      await _tap(tester, find.text('+ Première dépense'));
      final keypad = find.byType(KitKineticKeypadSheet);
      if (tester.widget<KitKineticKeypadSheet>(keypad).amount.pocket.code ==
          'BTC') {
        tester.widget<KitKineticKeypadSheet>(keypad).onPocket?.call();
        await tester.pumpAndSettle();
      }
      await _tap(tester, find.text('2'));
      await _tap(tester, find.text('Ajouter'), settle: false);
      await _awaitDismissal(tester, keypad);
      await tester.pumpAndSettle();
      final pending = (await deps.ledger.project(group)).provisionalExpenses;
      expect(pending, hasLength(1));
      expect((pending.single.payload as ExpenseAdded).t0Rate, isNull);
      expect(lookups, greaterThanOrEqualTo(2));
      await tester.pump(const Duration(seconds: 5));
      quote.complete(demoRate(Currency.eur, now, spot: false));
      var projection = await deps.ledger.project(group);
      for (
        var i = 0;
        i < 150 && projection.provisionalExpenses.isNotEmpty;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 20));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        projection = await deps.ledger.project(group);
      }
      expect(projection.provisionalExpenses, isEmpty);
      expect(
        projection.finalizedExpenseRates[pending.single.opId]?.finality,
        RateFinality.finalized,
      );
    } finally {
      if (!quote.isCompleted) quote.complete(null);
      await tester.pumpWidget(const SizedBox.shrink());
      await _close(tester, deps);
    }
  });

  testWidgets(
    'an unreadable last active journal leaves healthy groups usable',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final (workspace, healthy, ledger, secrets) = (await tester.runAsync(
        () async {
          final ledger = _UnreadableGroupLedger();
          final secrets = _TestPersistentSecrets();
          final workspace = GroupWorkspace(
            ledger: ledger,
            secrets: secrets,
            keys: BagatelleKeyManager(secrets),
            syncStore: SyncStore.memory(),
            historicalQuote: (_, _) async => null,
            spotQuote: (_) async => null,
            inviteBase: Uri.parse('bagatelle://invite'),
          );
          Future<GroupId> create(String title) => workspace.create(
            title: title,
            members: [(name: 'Alice', weight: 1), (name: 'Bob', weight: 1)],
            currency: Currency.eur,
            policy: AccountingPolicy.twoPocketFiatPreserved,
          );
          final healthy = await create('Voyage disponible');
          final broken = await create('Voyage indisponible');
          await workspace.activate(broken);
          expect(await workspace.lastActiveGroup(), broken);
          ledger.unreadable = broken;
          return (workspace, healthy, ledger, secrets);
        },
      ))!;
      try {
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('fr'),
            localizationsDelegates:
                BagatelleLocalizations.localizationsDelegates,
            supportedLocales: BagatelleLocalizations.supportedLocales,
            home: GroupScreen(workspace: workspace),
          ),
        );
        await _awaitWidget(
          tester,
          find.text('Lecture seule — stockage indisponible'),
        );
        expect(find.text('Voyage indisponible'), findsOneWidget);
        expect(find.byType(KitPersonalBalance), findsNothing);
        expect(find.byType(KitFormattedAmount), findsNothing);
        await _tap(tester, find.text('Mes groupes'));
        expect(
          find.text('Lecture seule — stockage indisponible').hitTestable(),
          findsOneWidget,
        );
        await _tap(tester, find.text('Voyage disponible'));
        await _tap(tester, find.text('+ Première dépense'));
        await _tap(tester, find.text('4').hitTestable());
        final title = find
            .descendant(
              of: find.byType(KitKineticKeypadSheet),
              matching: find.byType(EditableText),
            )
            .first;
        await tester.enterText(title, 'Train de secours');
        await _tap(tester, find.text('Ajouter'), settle: false);
        await _awaitDismissal(tester, find.byType(KitKineticKeypadSheet));
        await _awaitWidget(tester, find.text('Train de secours'));
        expect(
          (await ledger.readOps(healthy)).last.op.payload,
          isA<ExpenseAdded>(),
        );
        await expectLater(ledger.readOps(ledger.unreadable!), throwsStateError);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        Future<void> close() async {
          await workspace.dispose();
          await workspace.syncStore.close();
          await ledger.close();
          secrets.close();
        }

        var closed = false;
        final closing = close().whenComplete(() => closed = true);
        for (var i = 0; i < 100 && !closed; i++) {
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

  testWidgets('inactive preserves Undo, hidden commits a pending deletion', (
    tester,
  ) async {
    final deps = (await tester.runAsync(
      () => AppDependencies.open(inMemory: true, spotQuote: (_) async => null),
    ))!;
    try {
      final (group, expense) = (await tester.runAsync(() async {
        final workspace = deps.workspace;
        final group = await workspace.create(
          title: 'Voyage',
          members: [(name: 'Alice', weight: 1), (name: 'Bob', weight: 1)],
          currency: Currency.eur,
          policy: AccountingPolicy.twoPocketFiatPreserved,
        );
        final projection = await workspace.project(group);
        final cubit = ExpensesCubit(
          workspace,
          group,
          projection: projection,
          policy: AccountingPolicy.twoPocketFiatPreserved,
          fiat: Currency.eur,
          pocket: Pocket.fiat(Currency.eur),
          payer: MemberId('m0'),
          members: projection.members,
        );
        try {
          cubit.setDigits('12');
          return (group, (await cubit.save('Train'))!);
        } finally {
          await cubit.close();
        }
      }))!;
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        BagatelleApp(initialLocale: const Locale('fr'), dependencies: deps),
      );
      await _tap(tester, find.text('Voyage'));
      await _tap(tester, find.text('Train'));
      await _awaitWidget(tester, find.text('Détail de la dépense'));
      await _tapInSheet(tester, 'Plus d’options');
      await _tapInSheet(tester, 'Supprimer');
      await _tap(tester, find.text('Supprimer la dépense'));
      expect(find.text('Annuler'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      expect(find.text('Annuler'), findsOneWidget);
      expect((await deps.ledger.project(group)).voidedOpIds, isEmpty);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect((await deps.ledger.project(group)).voidedOpIds, isEmpty);
      expect(find.text('Annuler'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      // Queue a marker behind lifecycle writes without advancing Undo time.
      Set<OpId>? voided;
      unawaited(
        deps.workspace.activate(group).then((_) async {
          voided = (await deps.ledger.project(group)).voidedOpIds;
        }),
      );
      for (var i = 0; i < 100 && voided == null; i++) {
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
      }
      expect(voided, contains(expense.opId));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.byType(KitFloatingToast), findsNothing);
      expect(find.text('Annuler'), findsNothing);
    } finally {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(const SizedBox.shrink());
      await _close(tester, deps);
    }
  });

  for (final (originalOpen, staleAt) in [
    (true, null),
    (false, null),
    (true, 'before opening'),
    (true, 'during undo'),
  ]) {
    testWidgets(
      'settlement history does not offer dead lifecycle actions (original request open: $originalOpen, dispute changes: $staleAt)',
      (tester) async {
        final deps = (await tester.runAsync(
          () => AppDependencies.open(
            inMemory: true,
            spotQuote: (_) async => null,
          ),
        ))!;
        final peer = (await tester.runAsync(
          () => AppDependencies.open(inMemory: true),
        ))!;
        try {
          final (group, contestedId) = (await tester.runAsync(() async {
            final workspace = deps.workspace;
            final group = await workspace.create(
              title: 'Historique',
              members: [(name: 'Alice', weight: 1), (name: 'Bob', weight: 1)],
              currency: Currency.eur,
              policy: AccountingPolicy.twoPocketFiatPreserved,
            );
            final alice = MemberId('m0');
            final bob = MemberId('m1');
            final link = await workspace.inviteLink(group);
            await peer.workspace.join(link.fragment);
            await peer.workspace.claim(group, bob);
            Future<void> merge(GroupWorkspace from, GroupWorkspace to) async {
              final rows = await from.ledger.readOps(group);
              await to.ledger.merge(rows.map((row) => row.entry));
            }

            await merge(peer.workspace, workspace);
            await workspace.append(
              group,
              ExpenseAdded(
                kind: ExpenseKind.expense,
                pocket: Pocket.fiat(Currency.eur),
                amount: BigInt.from(7950),
                payerId: bob,
                participants: [ExpenseShareSpec(memberId: alice)],
                occurredAtUtcMinute: workspace.nowMinute,
              ),
            );
            SettlementRecorded record(int number, {String? requestId}) =>
                SettlementRecorded(
                  settlementId: '$number' * 32,
                  payerId: alice,
                  payeeId: bob,
                  pocket: Pocket.fiat(Currency.eur),
                  amountDischarged: BigInt.from(number * 100),
                  requestId: requestId,
                );
            final withdrawn = await workspace.append(group, record(1));
            await workspace.append(
              group,
              SettlementWithdrawn(settlementOpId: withdrawn.opId),
            );
            final confirmed = await workspace.append(group, record(2));
            await merge(workspace, peer.workspace);
            await peer.workspace.append(
              group,
              SettlementConfirmed(settlementOpId: confirmed.opId),
            );
            final request = 'e' * 32;
            await peer.workspace.append(
              group,
              SettlementRequested(
                requestId: request,
                creditorId: bob,
                debtorId: alice,
                pocket: Pocket.fiat(Currency.eur),
                amount: BigInt.from(700),
              ),
            );
            final contested = await peer.workspace.append(
              group,
              record(3, requestId: request),
            );
            await merge(peer.workspace, workspace);
            await workspace.append(
              group,
              SettlementContested(
                settlementOpId: contested.opId,
                reasonCode: 'disputed',
              ),
            );
            if (!originalOpen) {
              await merge(workspace, peer.workspace);
              await peer.workspace.append(group, record(7, requestId: request));
              await peer.workspace.append(
                group,
                SettlementRequested(
                  requestId: 'f' * 32,
                  creditorId: bob,
                  debtorId: alice,
                  pocket: Pocket.fiat(Currency.eur),
                  amount: BigInt.from(600),
                ),
              );
              await merge(peer.workspace, workspace);
              final requests = (await workspace.project(group))
                  .openSettlementRequests;
              expect(requests.keys, contains('f' * 32));
              expect(requests.keys, isNot(contains(request)));
            }
            return (group, contested.opId);
          }))!;
          Future<void> withdrawAtPeer() async {
            await tester.runAsync(() async {
              await peer.ledger.merge(
                (await deps.ledger.readOps(group)).map((row) => row.entry),
              );
              await peer.workspace.append(
                group,
                SettlementWithdrawn(settlementOpId: contestedId),
              );
              await deps.ledger.merge(
                (await peer.ledger.readOps(group)).map((row) => row.entry),
              );
              expect(
                (await deps.workspace.project(group))
                    .settlements[contestedId]!
                    .contestReasonCode,
                isNull,
              );
            });
          }

          await tester.binding.setSurfaceSize(const Size(390, 844));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          await tester.pumpWidget(
            BagatelleApp(initialLocale: const Locale('fr'), dependencies: deps),
          );
          await _tap(tester, find.text('Historique'));
          await _tap(tester, find.text('Soldes'));
          await _tap(
            tester,
            find.text('Voir l’historique (${originalOpen ? 3 : 4})'),
          );
          Future<void> check(
            int amount,
            String message, {
            bool recreate = false,
          }) async {
            await _tap(
              tester,
              find.byWidgetPredicate(
                (widget) =>
                    widget is KitAmountRow &&
                    widget.title == 'Toi → Bob' &&
                    (widget.subtitle?.contains(' · ') ?? false) &&
                    widget.amount.exactUnits == BigInt.from(amount),
              ),
            );
            await _awaitWidget(tester, find.text('Détail du remboursement'));
            expect(find.text(message).hitTestable(), findsOneWidget);
            expect(find.text('Confirmer réception'), findsNothing);
            expect(find.text('Contester'), findsNothing);
            expect(find.text('Retirer ma déclaration'), findsNothing);
            if (recreate) {
              if (staleAt == 'before opening') {
                await withdrawAtPeer();
                await _tap(
                  tester,
                  find.text('Nouvelle déclaration'),
                  settle: false,
                );
                await _awaitWidget(
                  tester,
                  find.text(
                    'Le règlement a changé ou n’a pas pu être enregistré.',
                  ),
                );
                expect(find.byType(KitSettlementRecordSheet), findsNothing);
                return;
              }
              final before = (await deps.ledger.readOps(group)).length;
              await _tap(tester, find.text('Nouvelle déclaration'));
              if (!originalOpen) {
                await _awaitWidget(tester, find.text('Quelle demande ?'));
                await _tap(tester, find.text('Sans demande'));
              }
              final form = find.byType(KitSettlementRecordSheet);
              await _awaitWidget(tester, form);
              expect(
                tester.widget<KitSettlementRecordSheet>(form).amount.exactUnits,
                BigInt.from(300),
              );
              expect(
                find.textContaining(
                  'Dette actuelle : ${originalOpen ? '77,50' : '70,50'}',
                ),
                findsOneWidget,
              );
              if (!originalOpen) {
                expect(find.text('Aucune demande liée.'), findsOneWidget);
              }
              expect((await deps.ledger.readOps(group)).length, before);
              expect(deps.workspace.pendingRepayment.active, isNull);
              await _tap(
                tester,
                find.text('Enregistrer le remboursement'),
                settle: false,
              );
              await _awaitDismissal(tester, form);
              expect(
                deps.workspace.pendingRepayment.active!.record.requestId,
                originalOpen ? 'e' * 32 : null,
              );
              final declaration =
                  deps.workspace.pendingRepayment.active!.record;
              if (staleAt == 'during undo') {
                await withdrawAtPeer();
                expect(
                  await tester.runAsync(deps.workspace.pendingRepayment.flush),
                  isFalse,
                );
                final projection = (await tester.runAsync(
                  () => deps.workspace.project(group),
                ))!;
                expect(
                  projection.settlements.values.any(
                    (item) =>
                        item.record.settlementId == declaration.settlementId,
                  ),
                  isFalse,
                );
                return;
              }
              expect(
                await tester.runAsync(deps.workspace.pendingRepayment.flush),
                isTrue,
              );
              final saved =
                  (await tester.runAsync(
                    () => deps.workspace.project(group),
                  ))!.settlements.values.singleWhere(
                    (entry) =>
                        entry.record.settlementId == declaration.settlementId,
                  );
              expect(saved.record.requestId, originalOpen ? 'e' * 32 : null);
              return;
            } else {
              expect(find.text('Nouvelle déclaration'), findsNothing);
            }
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
          }

          await check(100, 'Retiré');
          await check(200, 'Réception confirmée');
          await check(300, 'Contesté', recreate: true);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await _close(tester, deps);
          await _close(tester, peer);
        }
      },
    );
  }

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
        BagatelleApp(
          initialLocale: const Locale('fr'),
          initialRoute: '/prototype',
          dependencies: deps,
        ),
      );
      expect(find.text('Préparation de la démo Lisbonne…'), findsOneWidget);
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
      await tester.pumpWidget(
        BagatelleApp(
          initialLocale: const Locale('fr'),
          dependencies: deps,
          io: io,
        ),
      );
      await _tap(tester, find.text('Rejoindre avec une invitation'));
      await _awaitWidget(tester, find.text('Rejoindre'));
      await tester.tap(find.text('Rejoindre'));
      await tester.pump();
      expect(
        find.text(
          "Colle un lien d'invitation #bagatelle=… avant de continuer.",
        ),
        findsOneWidget,
      );
      await _tap(tester, find.text('Coller'));
      await _awaitWidget(tester, find.text('Coller manuellement'));
      final invitation = tester.widget<EditableText>(
        find.byType(EditableText).last,
      );
      expect(invitation.enableSuggestions, isFalse);
      expect(invitation.autocorrect, isFalse);
      expect(invitation.enableIMEPersonalizedLearning, isFalse);
      expect(invitation.obscureText, isFalse);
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
      await tester.pumpWidget(
        BagatelleApp(initialLocale: const Locale('fr'), dependencies: deps),
      );
      await _tap(tester, find.text('Soldes après annulation'));
      await _tap(tester, find.text('Soldes'));
      expect(find.text('Rien à régler'), findsNothing);
      final transfer = tester.widget<KitAmountRow>(
        find.widgetWithText(KitAmountRow, 'Tu dois à Bob'),
      );
      expect((transfer.title, transfer.amount.raw), ('Tu dois à Bob', '3,00'));
      await _tap(tester, find.widgetWithText(KitAmountRow, 'Tu dois à Bob'));
      final card = tester.widget<KitSettlementActionCard>(
        find.byType(KitSettlementActionCard),
      );
      expect(
        (card.from, card.to, card.amount.exactUnits, card.amount.pocket.code),
        ('Toi', 'Bob', BigInt.from(300), 'EUR'),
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
        () async => tester.pumpWidget(
          const BagatelleApp(
            initialLocale: Locale('fr'),
            initialRoute: '/prototype',
          ),
        ),
      );
      await _awaitWidget(tester, find.byType(KitStaySummaryStrip));
      final otherPocket = find.bySemanticsLabel('Bitcoin · Tu dois 2 300 sats');
      expect(otherPocket, findsOneWidget);
      expect(
        find.textContaining(
          RegExp(r'Bitcoin · Tu dois.*2\s300\ssats'),
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: otherPocket,
          matching: find.byType(KitSatoshiGlyph),
        ),
        findsNothing,
      );
      expect(find.byType(KitBitcoinGlyph), findsNothing);
      expect(
        find.textContaining('sats sats', findRichText: true),
        findsNothing,
      );
      for (final title in ['Pastéis de Belém', 'Dîner à la terrasse']) {
        final tile = find.ancestor(
          of: find.text(title),
          matching: find.byType(KitExpenseListTile),
        );
        expect(
          tester.widget<KitExpenseListTile>(tile).categoryKind,
          KitCategoryKind.food,
        );
      }
      await tester.scrollUntilVisible(
        find.text('Appartement · Alfama'),
        250,
        scrollable: find
            .descendant(
              of: find.byKey(const PageStorageKey('expenses-mobile')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      final lodging = find.ancestor(
        of: find.text('Appartement · Alfama'),
        matching: find.byType(KitExpenseListTile),
      );
      expect(
        tester.widget<KitExpenseListTile>(lodging).categoryKind,
        KitCategoryKind.lodging,
      );
      expect(find.byType(KitTotemSculpture), findsNothing);
      await _tap(tester, find.bySemanticsLabel('Menu'));
      await tester.scrollUntilVisible(
        find.text('Et si gardé en BTC'),
        140,
        scrollable: find.byType(Scrollable).last,
      );
      final btcSetting = find.ancestor(
        of: find.text('Et si gardé en BTC'),
        matching: find.byType(KitTextControl),
      );
      expect(
        find.descendant(of: btcSetting, matching: find.byType(KitBitcoinGlyph)),
        findsNothing,
      );
      expect(find.byType(KitTimeTravelCard), findsNothing);
      await _tap(tester, btcSetting);
      final travel = tester.widget<KitTimeTravelCard>(
        find.byType(KitTimeTravelCard),
      );
      expect(travel.frozen.pocket.isSats, isTrue);
      expect(travel.frozen.exactUnits, greaterThan(BigInt.zero));
      expect(travel.current.exactUnits, greaterThan(BigInt.zero));
      expect(
        travel.delta.exactUnits,
        travel.frozen.exactUnits! - travel.current.exactUnits!,
      );
      expect(find.text('Valeur aujourd’hui'), findsOneWidget);
      expect(find.textContaining('T_now'), findsNothing);
      await _tap(tester, find.bySemanticsLabel('Fermer'));
      await _tap(tester, find.text('Soldes'));
      expect(find.byType(KitTotemSculpture), findsOneWidget);
      await _tap(tester, find.bySemanticsLabel('Voir les soldes en bitcoin'));
      final amount = find.descendant(
        of: find.byType(KitPersonalBalance),
        matching: find.byType(KitFormattedAmount),
      );
      expect(
        find.descendant(of: amount, matching: find.byType(KitSatoshiGlyph)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: amount,
          matching: find.textContaining('sats', findRichText: true),
        ),
        findsNothing,
      );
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
        reserveSlots: true,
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
      () async => tester.pumpWidget(
        BagatelleApp(initialLocale: const Locale('fr'), dependencies: joined),
      ),
    );
    try {
      await _awaitWidget(tester, find.text('+ Première dépense'));
      expect((await joined.ledger.listGroups()).single.groupId, group);
      expect(find.text('Choisir ma place'), findsNothing);
      expect(await joined.workspace.currentMember(group), MemberId('m1'));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(
        () async => tester.pumpWidget(
          BagatelleApp(initialLocale: const Locale('fr'), dependencies: joined),
        ),
      );
      await _awaitWidget(
        tester,
        find.byWidgetPredicate(
          (widget) =>
              widget is Text &&
              {'+ Créer un groupe', '+ Première dépense'}.contains(widget.data),
        ),
      );
      expect(find.text('+ Créer un groupe'), findsNothing);
      expect(find.text('+ Première dépense'), findsOneWidget);
      expect(joined.consumeInitialFragment(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await _close(tester, joined);
      await _close(tester, creator);
    }
  });

  for (final sheet in ['none', 'filled expense', 'invite', 'participant']) {
    testWidgets(
      'an Android invite arriving while open joins its group (sheet: $sheet)',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        try {
          final creator = (await tester.runAsync(
            () => AppDependencies.open(inMemory: true),
          ))!;
          final joined = (await tester.runAsync(
            () => AppDependencies.open(
              inMemory: true,
              spotQuote: (_) async => null,
            ),
          ))!;
          try {
            final group = (await tester.runAsync(
              () => creator.workspace.create(
                title: 'Invitation Android',
                members: [(name: 'Alice', weight: 1), (name: 'Bob', weight: 1)],
                currency: Currency.eur,
                policy: AccountingPolicy.twoPocketFiatPreserved,
                reserveSlots: true,
              ),
            ))!;
            final link = (await tester.runAsync(
              () => creator.workspace.inviteLink(
                group,
                targetMemberId: MemberId('m1'),
              ),
            ))!;
            GroupId? original;
            if (sheet != 'none') {
              original = (await tester.runAsync(
                () => joined.workspace.create(
                  title: 'Autre voyage',
                  members: [
                    (name: 'Inès', weight: 1),
                    (name: 'Zoe', weight: 1),
                  ],
                  currency: Currency.eur,
                  policy: AccountingPolicy.twoPocketFiatPreserved,
                  reserveSlots: true,
                ),
              ))!;
            }
            await tester.pumpWidget(
              BagatelleApp(
                initialLocale: const Locale('fr'),
                dependencies: joined,
              ),
            );
            if (sheet != 'none') {
              await _tap(tester, find.text('Autre voyage'));
            }
            if (sheet == 'filled expense') {
              await _tap(tester, find.text('+ Première dépense'));
              await _tap(tester, find.text('4').hitTestable());
              final title = find
                  .descendant(
                    of: find.byType(KitKineticKeypadSheet),
                    matching: find.byType(EditableText),
                  )
                  .first;
              await _awaitWidget(tester, title);
              await tester.enterText(title, 'Train à garder');
              await tester.pumpAndSettle();
            } else if (sheet == 'invite') {
              await _tap(tester, find.bySemanticsLabel('Menu'));
              await _tap(tester, find.text('Inviter des amis').last);
              await _awaitWidget(tester, find.byType(KitInvitePass));
              await _tap(tester, find.text('Avancé'));
              expect(find.text('Lien réservé · Zoe'), findsOneWidget);
            } else if (sheet == 'participant') {
              await _tap(tester, find.bySemanticsLabel('Menu'));
              await _tap(tester, find.text('Participants').hitTestable());
              await _tap(tester, find.text('Renommer Zoe').hitTestable());
              await _awaitWidget(tester, find.text('Renommer le participant'));
              await tester.enterText(find.byType(EditableText), 'Zoé à garder');
            } else {
              await _awaitWidget(tester, find.text('+ Créer un groupe'));
            }
            final superseded = sheet == 'filled expense'
                ? await tester.runAsync(() async {
                    final id = await creator.workspace.create(
                      title: 'Superseded Android invite',
                      members: [(name: 'Alice', weight: 1)],
                      currency: Currency.eur,
                      policy: AccountingPolicy.twoPocketFiatPreserved,
                    );
                    final older = await creator.workspace.inviteLink(id);
                    return (id, older.fragment);
                  })
                : null;
            if (superseded case (_, final fragment)?) {
              await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
                'org.ethicnology.bagatelle/deeplink',
                const StandardMethodCodec().encodeMethodCall(
                  MethodCall('onLink', '#$fragment'),
                ),
                null,
              );
              await _awaitWidget(
                tester,
                find.text(
                  'Invitation en attente. Elle s’ouvrira après cette action.',
                ),
              );
            }
            await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
              'org.ethicnology.bagatelle/deeplink',
              const StandardMethodCodec().encodeMethodCall(
                MethodCall('onLink', '#${link.fragment}'),
              ),
              null,
            );
            if (sheet != 'none') {
              final retained = find
                  .text(
                    'Invitation en attente. Elle s’ouvrira après cette action.',
                  )
                  .hitTestable();
              await _awaitWidget(tester, retained);
              expect(
                find.ancestor(
                  of: retained,
                  matching: find.byWidgetPredicate(
                    (widget) =>
                        widget is Semantics &&
                        widget.properties.liveRegion == true,
                  ),
                ),
                findsOneWidget,
              );
              expect(await joined.ledger.readLocalGroup(group), isNull);
              if (sheet == 'invite') {
                expect(find.text('Lien réservé · Zoe'), findsOneWidget);
                expect(find.text('Lien réservé · Bob'), findsNothing);
              } else {
                expect(
                  tester
                      .widget<EditableText>(find.byType(EditableText))
                      .controller
                      .text,
                  sheet == 'participant' ? 'Zoé à garder' : 'Train à garder',
                );
              }
              await tester.binding.handlePopRoute();
              await tester.pumpAndSettle();
              expect(
                (await joined.workspace.project(original!)).expenses,
                isEmpty,
              );
            }
            await _awaitWidget(tester, find.text('Invitation Android'));
            await _awaitWidget(tester, find.text('+ Première dépense'));
            expect(await joined.workspace.currentMember(group), MemberId('m1'));
            if (superseded case (final id, _)?) {
              expect(await joined.ledger.readLocalGroup(id), isNull);
            }
          } finally {
            await tester.pumpWidget(const SizedBox.shrink());
            await _close(tester, joined);
            await _close(tester, creator);
          }
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  }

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
      await tester.runAsync(() async {
        final group = await deps.workspace.create(
          title: 'Recent fixture',
          members: [(name: 'Alice', weight: 1)],
          currency: Currency.eur,
          policy: AccountingPolicy.twoPocketFiatPreserved,
        );
        await deps.workspace.activate(group);
      });
      await tester.pumpWidget(
        BagatelleApp(initialLocale: const Locale('fr'), dependencies: deps),
      );
      await _awaitWidget(tester, find.text(invalid));
      await _awaitWidget(tester, find.text('Recent fixture'));
      await _awaitWidget(tester, find.text('+ Première dépense'));
      expect(find.text(invalid), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        BagatelleApp(initialLocale: const Locale('fr'), dependencies: deps),
      );
      await _awaitWidget(tester, find.text('Recent fixture'));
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
    const privacy = MethodChannel('org.ethicnology.bagatelle/invite_privacy');
    final protection = <bool>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(privacy, (
      call,
    ) async {
      expect(call.method, 'setProtected');
      protection.add(call.arguments as bool);
      return null;
    });
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        privacy,
        null,
      );
    });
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
          reserveSlots: true,
        ),
      );
      await tester.pumpWidget(
        BagatelleApp(initialLocale: const Locale('fr'), dependencies: deps),
      );
      await _tap(tester, find.text('Chalet'));
      await _tap(tester, find.bySemanticsLabel('Menu'));
      await _tap(tester, find.text('Inviter des amis').last);
      await _awaitWidget(tester, find.byType(KitInvitePass));
      expect(find.bySemanticsLabel('Fermer'), findsNothing);
      expect(find.bySemanticsLabel('Retour'), findsOneWidget);

      GroupInvite shown() => InviteFragmentCodec.decode(
        tester
            .widget<KitInvitePass>(find.byType(KitInvitePass))
            .invite
            .link
            .fragment,
      );
      await _awaitWidget(tester, find.byType(KitInvitePass));
      final first = shown();
      expect(first.targetMemberId, isNull);
      expect(first.slotClaimSecret32, isNull);
      await _tap(tester, find.text('Avancé'));
      await _tap(tester, find.text('Lien réservé · Bao'), settle: false);
      await _awaitWidget(tester, find.text('Partager le lien réservé'));
      final firstKey = shown().takeSlotClaimSecret32()!;
      await _tap(tester, find.text('Lien réservé · Cam'), settle: false);
      await _awaitWidget(
        tester,
        find.byWidgetPredicate(
          (widget) =>
              widget is KitInvitePass &&
              InviteFragmentCodec.decode(widget.invite.link.fragment)
                      .targetMemberId ==
                  MemberId('m2'),
        ),
      );
      final second = shown();
      expect(second.targetMemberId, MemberId('m2'));
      final secondKey = second.takeSlotClaimSecret32()!;
      expect(Bytes32(firstKey), isNot(Bytes32(secondKey)));
      firstKey.fillRange(0, firstKey.length, 0);
      secondKey.fillRange(0, secondKey.length, 0);
      await _tap(tester, find.text('Lien du groupe'), settle: false);
      await _awaitWidget(tester, find.byType(KitInvitePass));
      final generic = shown();
      expect(generic.targetMemberId, isNull);
      expect(generic.slotClaimSecret32, isNull);
      expect(protection, [true]);
      await tester.tap(find.bySemanticsLabel('Retour'));
      await tester.pumpAndSettle();
      await _awaitDismissal(tester, find.byType(KitInvitePass));
      for (var frame = 0; frame < 30 && protection.length < 2; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(protection, [true, false]);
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
        reserveSlots: true,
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
        () async => tester.pumpWidget(
          BagatelleApp(initialLocale: const Locale('fr'), dependencies: deps),
        ),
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
      expect(find.text('Bao').hitTestable(), findsNothing);
      expect(find.text('+ Ajouter mon prénom'), findsOneWidget);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await _close(tester, deps);
      await _close(tester, creator);
    }
  });

  testWidgets(
    'generic Android route opens an identity chooser and + resumes the draft',
    (tester) async {
      final author = (await tester.runAsync(
        () => AppDependencies.open(inMemory: true),
      ))!;
      final peer = (await tester.runAsync(
        () => AppDependencies.open(
          inMemory: true,
          spotQuote: (_) async => null,
          historicalQuote: (_, _) async => null,
        ),
      ))!;
      try {
        final group = (await tester.runAsync(
          () => author.workspace.create(
            title: 'Lyon',
            members: [(name: 'Camille', weight: 1), (name: 'Jules', weight: 1)],
            currency: Currency.eur,
            policy: AccountingPolicy.twoPocketFiatPreserved,
          ),
        ))!;
        final link = (await tester.runAsync(
          () => author.workspace.inviteLink(group),
        ))!;
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          BagatelleApp(
            initialLocale: const Locale('fr'),
            dependencies: peer,
            initialRoute: 'bagatelle://join/#${link.fragment}',
          ),
        );
        await _awaitWidget(tester, find.text('Qui es-tu ?'));
        expect(find.text('+ Ajouter mon prénom'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await _tap(tester, find.bySemanticsLabel('Ajouter une dépense'));
        await _tap(tester, find.text('Jules').hitTestable(), settle: false);
        await _awaitWidget(tester, find.byType(KitKineticKeypadSheet));
        expect(await peer.workspace.currentMember(group), MemberId('m1'));
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await _close(tester, peer);
        await _close(tester, author);
      }
    },
  );

  testWidgets(
    'date and split survive adding a member; expense can be edited, duplicated and found',
    (tester) async {
      final deps = (await tester.runAsync(
        () => AppDependencies.open(
          inMemory: true,
          clock: () => DateTime(2026, 12, 26, 15),
          historicalQuote: (currency, at) async {
            final date = DateTime.fromMillisecondsSinceEpoch(
              at * 60000,
              isUtc: true,
            );
            // Use two distinct exact synthetic quotes for the date-change branch.
            return demoRate(currency, date, spot: date.toLocal().day == 23);
          },
          spotQuote: (_) async => null,
        ),
      ))!;
      try {
        final group = (await tester.runAsync(
          () => deps.workspace.create(
            title: 'Lyon',
            members: [(name: 'Camille', weight: 1), (name: 'Jules', weight: 1)],
            currency: Currency.eur,
            policy: AccountingPolicy.twoPocketFiatPreserved,
          ),
        ))!;
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          BagatelleApp(initialLocale: const Locale('fr'), dependencies: deps),
        );
        await _tap(tester, find.text('Lyon'));
        await _tap(tester, find.bySemanticsLabel('Ajouter une dépense'));
        await tester.enterText(find.byType(EditableText).first, 'Pizzas');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await _tap(
          tester,
          find.byKey(const ValueKey('kit-mobile-amount-control')),
        );
        await _tap(tester, find.text('4'));
        await _tap(tester, find.text('2'));
        await _tap(tester, find.text('Terminer la saisie'));
        await _tap(
          tester,
          find.descendant(
            of: find.byType(KitKineticKeypadSheet),
            matching: find.bySemanticsLabel('Catégorie : Général'),
          ),
        );
        await _tap(tester, find.text('Resto / Bar'));
        await _tap(tester, find.bySemanticsLabel('Date : Aujourd’hui'));
        await _tap(tester, find.text('22'));
        await _tap(tester, find.text('Pour 2'));
        await _tap(tester, find.text('Parts'));
        await _tap(tester, find.bySemanticsLabel('Ajouter une part à Toi'));
        final keypad = find.byType(KitKineticKeypadSheet);
        final before = tester.widget<KitKineticKeypadSheet>(keypad);
        await _tap(tester, find.text('+ Ajouter un participant'));
        await tester.enterText(find.byType(EditableText).last, 'Lucas');
        await _tap(tester, find.text('Ajouter'), settle: false);
        await _awaitWidget(
          tester,
          find.byWidgetPredicate(
            (widget) =>
                widget is KitKineticKeypadSheet &&
                widget.participants.any((p) => p.name == 'Lucas'),
          ),
        );
        final after = tester.widget<KitKineticKeypadSheet>(keypad);
        expect(after.amount.raw, before.amount.raw);
        expect(after.titleController.text, 'Pizzas');
        expect(after.category, KitCategoryKind.food);
        expect(after.dateLabel, '22 décembre 2026');
        expect(after.splitMode, KitSplitMode.parts);
        expect(after.participants.map((p) => p.weight), [2, 1, 1]);
        await _tap(tester, find.text('Appliquer'));
        await _tap(tester, find.text('Ajouter'), settle: false);
        await _awaitDismissal(tester, keypad);
        final original = (await deps.workspace.project(group)).expenses.single;
        expect(original.t0Rate?.finality, RateFinality.finalized);
        // 65,332.50 EUR/BTC on December 22 in this fixture.
        expect(original.t0Rate?.btcToFiat.toString(), '130665/2');
        await tester.runAsync(() async {
          final expense = original.expense;
          final stored = (await deps.ledger.readOps(group))
              .singleWhere((row) => row.op.opId == original.effectiveOpId);
          await deps.workspace.append(
            group,
            ExpenseUpdated(
              targetExpenseOpId: original.rootOpId,
              replacesOpId: original.effectiveOpId,
              kind: expense.kind,
              pocket: expense.pocket,
              amount: expense.amount,
              payerId: expense.payerId,
              participants: expense.participants,
              occurredAtUtcMinute: expense.occurredAtUtcMinute,
              category: expense.category,
              t0Rate: original.t0Rate,
              labelCommitmentHex: expense.labelCommitmentHex,
              evidence: WireLightningEvidence(paymentHash: 'ab' * 32),
            ),
            openings: stored.openings,
          );
        });
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(
          BagatelleApp(initialLocale: const Locale('fr'), dependencies: deps),
        );
        await _tap(tester, find.text('Pizzas').hitTestable());
        await _tap(tester, find.text('Modifier'));
        await _awaitWidget(tester, find.text('Modifier la dépense'));
        await tester.enterText(
          find.byType(EditableText).first,
          'Pizzas et boissons',
        );
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await _tap(
          tester,
          find.byKey(const ValueKey('kit-mobile-amount-control')),
        );
        await _tap(tester, find.text('5'));
        await _tap(tester, find.text('Terminer la saisie'));
        await _tap(tester, find.text('Pour 3'));
        await _tap(tester, find.text('Égal'));
        await _tap(tester, find.text('Appliquer'));
        await _tap(tester, find.text('Enregistrer'), settle: false);
        await _awaitDismissal(tester, keypad);
        final sameDate = (await deps.workspace.project(group)).expenses.single;
        expect(
          sameDate.expense.occurredAtUtcMinute,
          original.expense.occurredAtUtcMinute,
        );
        expect(sameDate.t0Rate?.observedAtUtc, original.t0Rate!.observedAtUtc);
        expect(sameDate.t0Rate?.btcToFiat, original.t0Rate!.btcToFiat);
        await _tap(tester, find.text('Pizzas et boissons'));
        await _tap(tester, find.text('Modifier'));
        await _awaitWidget(tester, find.text('Modifier la dépense'));
        await _tap(tester, find.bySemanticsLabel('Date : 22 décembre 2026'));
        await _tap(tester, find.text('23'));
        await _tap(tester, find.text('Enregistrer'), settle: false);
        await _awaitDismissal(tester, keypad);
        await _tap(tester, find.text('Pizzas et boissons'));
        await tester.scrollUntilVisible(
          find.text('Modifié par toi'),
          160,
          scrollable: find
              .descendant(
                of: find.byType(ListView).last,
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(find.text('Modifié par toi').hitTestable(), findsOneWidget);
        await _tap(tester, find.text('Dupliquer'));
        await _awaitWidget(tester, find.bySemanticsLabel('Date : Aujourd’hui'));
        await _tap(tester, find.text('Ajouter'), settle: false);
        await _awaitDismissal(tester, keypad);
        final projection = await deps.workspace.project(group);
        expect(projection.expenses, hasLength(2));
        final revised = projection.expenses.singleWhere(
          (item) => item.expense is ExpenseUpdated,
        );
        final copied = projection.expenses.singleWhere(
          (item) => item.expense is ExpenseAdded,
        );
        expect(revised.rootOpId, original.rootOpId);
        expect(revised.effectiveOpId, isNot(original.effectiveOpId));
        expect(
          revised.expense.occurredAtUtcMinute,
          original.expense.occurredAtUtcMinute + 1440,
        );
        expect(
          revised.t0Rate?.observedAtUtc,
          original.t0Rate!.observedAtUtc.add(const Duration(days: 1)),
        );
        // 91,000.50 EUR/BTC on December 23 in this fixture.
        expect(revised.t0Rate?.btcToFiat.toString(), '182001/2');
        expect(revised.expense.evidence is WireLightningEvidence, isTrue);
        expect(copied.rootOpId, isNot(original.rootOpId));
        expect(copied.expense.occurredAtUtcMinute, deps.workspace.nowMinute);
        expect(copied.expense.amount, revised.expense.amount);
        expect(copied.expense.evidence, isNull);
        final filter = find.byType(KitExpenseFilterBar);
        await _tap(tester, find.bySemanticsLabel('Rechercher et filtrer'));
        await _awaitWidget(tester, filter);
        await _tap(tester, find.text('Rechercher'));
        await tester.enterText(find.byType(EditableText).first, 'Introuvable');
        await _awaitWidget(tester, find.text('Aucun résultat'));
        await tester.enterText(find.byType(EditableText).first, 'boissons');
        await _awaitWidget(tester, find.text('Pizzas et boissons'));
        tester.widget<KitExpenseFilterBar>(filter).onCategorySelected!(
          KitCategoryKind.transport,
        );
        await _awaitWidget(tester, find.text('Aucun résultat'));
        tester.widget<KitExpenseFilterBar>(filter).onClearCategory!();
        await tester.pumpAndSettle();
        await _tap(tester, find.byType(KitStaySummaryStrip));
        expect(
          find.textContaining('Total du groupe', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.textContaining('Ma part', findRichText: true),
          findsOneWidget,
        );
        expect((await deps.workspace.names(group)).values, contains('Lucas'));
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await _close(tester, deps);
      }
    },
  );

  testWidgets(
    'a suggested transfer is recorded and confirmed with one tap each',
    (tester) async {
      final author = (await tester.runAsync(
        () =>
            AppDependencies.open(inMemory: true, spotQuote: (_) async => null),
      ))!;
      final peer = (await tester.runAsync(
        () =>
            AppDependencies.open(inMemory: true, spotQuote: (_) async => null),
      ))!;
      try {
        final group = (await tester.runAsync(() async {
          final group = await author.workspace.create(
            title: 'Remboursements',
            members: [(name: 'Camille', weight: 1), (name: 'Jules', weight: 1)],
            currency: Currency.eur,
            policy: AccountingPolicy.twoPocketFiatPreserved,
          );
          final link = await author.workspace.inviteLink(group);
          await peer.workspace.join(link.fragment);
          await peer.workspace.claim(group, MemberId('m1'));
          await author.workspace.append(
            group,
            ExpenseAdded(
              kind: ExpenseKind.expense,
              pocket: Pocket.fiat(Currency.eur),
              amount: BigInt.from(8500),
              payerId: MemberId('m0'),
              participants: [ExpenseShareSpec(memberId: MemberId('m1'))],
              occurredAtUtcMinute: author.workspace.nowMinute,
            ),
          );
          final rows = await author.ledger.readOps(group);
          await peer.ledger.merge(rows.map((row) => row.entry));
          return group;
        }))!;
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          BagatelleApp(initialLocale: const Locale('fr'), dependencies: peer),
        );
        await _tap(tester, find.text('Remboursements'));
        await _tap(tester, find.text('Soldes'));
        await _tap(tester, find.text('Tu dois à Camille'));
        await _tap(tester, find.text('Marquer comme payé'), settle: false);
        await _awaitWidget(tester, find.textContaining('· En attente'));
        expect((await peer.workspace.project(group)).settlements, isEmpty);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await _awaitWidget(tester, find.text('Remboursement enregistré'));
        expect(find.byType(KitSettlementRecordSheet), findsNothing);
        expect((await peer.workspace.project(group)).settlements, hasLength(1));
        final rows = await peer.ledger.readOps(group);
        await tester.runAsync(
          () => author.ledger.merge(rows.map((row) => row.entry)),
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(
          BagatelleApp(initialLocale: const Locale('fr'), dependencies: author),
        );
        await _tap(tester, find.text('Remboursements'));
        await _tap(tester, find.text('Soldes'));
        await _tap(tester, find.text('Confirmer réception'), settle: false);
        await _awaitWidget(tester, find.text('Réception confirmée'));
        final confirmed = (await author.workspace.project(group))
            .settlements
            .values
            .single;
        expect(confirmed.verificationStatus, VerificationStatus.payeeConfirmed);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await _close(tester, peer);
        await _close(tester, author);
      }
    },
  );

  testWidgets(
    'creates a group, records both pockets, requests, pays, redacts and merges',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final deps = (await tester.runAsync(
        () => AppDependencies.open(
          inMemory: true,
          spotQuote: (_) async => null,
          historicalQuote: (_, _) async => null,
        ),
      ))!;
      final io = _Io();
      await tester.runAsync(
        () async => tester.pumpWidget(
          BagatelleApp(
            initialLocale: const Locale('fr'),
            dependencies: deps,
            io: io,
          ),
        ),
      );
      await _tap(tester, find.text('+ Créer un groupe'));
      expect(find.bySemanticsLabel('Fermer'), findsNothing);
      expect(find.bySemanticsLabel('Retour'), findsOneWidget);
      await tester.enterText(find.byType(EditableText).at(0), 'Auberge');
      await tester.enterText(find.byType(EditableText).at(1), 'Alex');
      await tester.enterText(find.byType(EditableText).at(2), 'Sam');
      await _tap(tester, find.text('Créer le groupe'), settle: false);
      expect(find.text('Création…'), findsOneWidget);
      await _tap(tester, find.text('+ Première dépense'));
      expect(find.bySemanticsLabel('Fermer'), findsOneWidget);
      expect(find.text('×'), findsOneWidget);
      expect(find.bySemanticsLabel('Retour'), findsNothing);
      expect(find.text('Nouvelle dépense'), findsOneWidget);
      final amount = find.byKey(const ValueKey('kit-mobile-amount-control'));
      expect(amount.hitTestable(), findsOneWidget);
      expect(
        find.descendant(of: amount, matching: find.byType(KitFormattedAmount)),
        findsOneWidget,
      );
      expect(find.text('Coller une facture Lightning'), findsNothing);
      await tester.enterText(find.byType(EditableText).first, 'Train');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await _tap(tester, amount);
      await _tap(tester, find.text('2'));
      await _tap(tester, find.text('4'));
      await _tap(tester, find.text('Ajouter'), settle: false);
      await _awaitDismissal(tester, find.byType(KitKineticKeypadSheet));
      await _awaitWidget(tester, find.text('Train'));
      final group = (await deps.ledger.listGroups()).single.groupId;
      await _tap(tester, find.bySemanticsLabel('Ajouter une dépense'));
      await _tap(tester, find.text('Terminer la saisie'));
      await _tap(tester, find.text('Pour 2'));
      expect(
        find.widgetWithText(KitSheetHeader, 'Répartition'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Retour'), findsOneWidget);
      expect(find.text('‹'), findsOneWidget);
      final entryClose = find.descendant(
        of: find.byType(KitKineticKeypadSheet),
        matching: find.bySemanticsLabel('Fermer'),
      );
      expect(entryClose, findsNothing);
      expect(find.text('Ajouter'), findsNothing);
      await _tap(tester, find.text('Coller une facture Lightning'));
      await _tap(tester, find.bySemanticsLabel('Retour'));
      await _awaitWidget(
        tester,
        find.text('Saisis un montant supérieur à zéro.'),
      );
      expect(find.text('1 cup coffee'), findsNothing);
      expect(
        find.text('Facture expirée : reçu historique uniquement.'),
        findsNothing,
      );
      await _tap(tester, find.text('Pour 2'));
      await _tap(tester, find.text('Coller une facture Lightning'));
      await _tap(tester, find.text('Appliquer'));
      await _awaitWidget(
        tester,
        find.text('Facture expirée : reçu historique uniquement.'),
      );
      expect(entryClose, findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(KitKineticKeypadSheet),
          matching: find.text('Coller une facture Lightning'),
        ),
        findsNothing,
      );
      await _tap(tester, find.text('Ajouter'), settle: false);
      await _awaitDismissal(tester, find.byType(KitKineticKeypadSheet));
      await _awaitWidget(tester, find.text('1 cup coffee'));
      final before = (await deps.ledger.project(group)).netBalancesByPocket;
      await _tap(tester, find.text('Soldes'));
      await _tap(tester, find.bySemanticsLabel('Voir les soldes en euros'));
      await _tap(
        tester,
        find.bySemanticsLabel(RegExp(r'Toi.*euros.*Pourquoi ce montant')),
      );
      final explanation = tester.widget<KitWhyAmountSheet>(
        find.byType(KitWhyAmountSheet),
      );
      expect(
        (
          explanation.member,
          explanation.balance.exactUnits,
          explanation.balance.pocket.code,
        ),
        ('Toi', BigInt.from(1200), 'EUR'),
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Sam te doit'));
      await _tap(tester, find.text('Demander'));
      await _awaitWidget(
        tester,
        find.text('Demande enregistrée · les soldes n’ont pas changé.'),
      );
      expect((await deps.ledger.project(group)).netBalancesByPocket, before);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      final fiatTransfer = find.byWidgetPredicate(
        (widget) =>
            widget is KitSettlementActionCard &&
            widget.amount.pocket.code == 'EUR',
      );
      Finder fiatAction(String label) =>
          find.descendant(of: fiatTransfer, matching: find.text(label));
      await _tap(tester, find.text('Sam te doit'));
      expect(fiatAction("J'ai payé"), findsNothing);
      await _tap(tester, fiatAction('Détails / Bitcoin'));
      expect(find.bySemanticsLabel('Fermer'), findsOneWidget);
      expect(find.bySemanticsLabel('Retour'), findsNothing);
      final recordSheet = find.byType(KitSettlementRecordSheet);
      Finder recordAction(String label) =>
          find.descendant(of: recordSheet, matching: find.text(label));
      expect(find.textContaining('J’ai reçu 12,00'), findsOneWidget);
      expect(find.textContaining('J’ai versé'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      final counterparty = (await tester.runAsync(() async {
        final link = await deps.workspace.inviteLink(group);
        final peer = await AppDependencies.open(
          inMemory: true,
          initialFragment: link.fragment,
          spotQuote: (_) async => null,
        );
        final entries = await deps.ledger.readOps(group);
        await peer.ledger.merge(entries.map((row) => row.entry));
        await peer.workspace.join(link.fragment);
        await peer.workspace.claim(group, MemberId('m1'));
        return peer;
      }))!;
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(
        () async => tester.pumpWidget(
          BagatelleApp(
            initialLocale: const Locale('fr'),
            dependencies: counterparty,
            io: io,
          ),
        ),
      );
      await _tap(tester, find.text('Soldes'));
      await _tap(tester, find.text('Tu dois à Alex'));
      await _tap(tester, fiatAction('Détails / Bitcoin'));
      expect(find.textContaining('J’ai versé 12,00'), findsOneWidget);
      expect(find.textContaining('J’ai reçu'), findsNothing);
      await _tap(tester, find.text('Justificatif de paiement'));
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
      await _tap(
        tester,
        recordAction('Enregistrer le remboursement'),
        settle: false,
      );
      await _awaitDismissal(tester, recordSheet);
      await _awaitWidget(tester, find.textContaining('· En attente'));
      expect((await counterparty.ledger.project(group)).settlements, isEmpty);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await _awaitWidget(tester, find.text('Remboursement enregistré'));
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
      await tester.pumpWidget(
        BagatelleApp(
          initialLocale: const Locale('fr'),
          dependencies: deps,
          io: io,
        ),
      );
      await _awaitWidget(tester, find.bySemanticsLabel('Ajouter une dépense'));
      io.backupOutcome = BackupSaveOutcome.handedOffUnconfirmed;
      await _tap(tester, find.bySemanticsLabel('Menu'));
      await _tap(tester, find.text('Exporter .bagatelle'));
      for (var attempt = 0; attempt < 100 && io.backup == null; attempt++) {
        await tester.pump(const Duration(milliseconds: 45));
        await tester.runAsync(
          () async => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
      }
      expect(io.backup, isNotNull);
      await tester.pumpAndSettle();
      expect(find.text('Sauvegarde .bagatelle exportée.'), findsNothing);
      io.backupOutcome = BackupSaveOutcome.confirmedSaved;
      await _tap(tester, find.bySemanticsLabel('Menu'));
      await _tap(tester, find.text('Exporter .bagatelle'));
      await _awaitWidget(tester, find.text('Sauvegarde .bagatelle exportée.'));
      expect(io.backup, isNotNull);
      await _tap(tester, find.text('Dépenses'));
      await _tap(tester, find.bySemanticsLabel('Voir les dépenses en euros'));
      await _tap(tester, find.text('Train'));
      await _awaitWidget(tester, find.text('Détail de la dépense'));
      await _tapInSheet(tester, 'Plus d’options');
      await _tapInSheet(tester, 'Supprimer');
      await _tap(tester, find.text('Supprimer la dépense'));
      await _tap(tester, find.bySemanticsLabel('Menu'));
      await tester.drag(find.byType(ListView).last, const Offset(0, -300));
      await tester.pumpAndSettle();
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
      expect(pass.invite.link.fragment, startsWith('bagatelle=v2.'));
      expect(pass.summary, isNot(contains(pass.invite.link.fragment)));
      expect(find.text('Partager le résumé'), findsNothing);
      await _tapInSheet(tester, 'Résumé texte (WhatsApp / Signal)');
      await _tapInSheet(tester, 'Partager le résumé');
      expect(io.shared, pass.summary);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await _tap(tester, find.bySemanticsLabel('Menu'));
      final technical = find.text('Options techniques');
      await tester.scrollUntilVisible(
        technical,
        150,
        scrollable: find.byType(Scrollable).last,
      );
      await _tap(tester, technical);
      await _tap(tester, find.text('Relais Nostr'));
      await _awaitWidget(tester, find.text('Relais Nostr'));
      expect(find.bySemanticsLabel('Fermer'), findsOneWidget);
      expect(find.bySemanticsLabel('Retour'), findsNothing);
      await _tap(tester, find.bySemanticsLabel('Fermer'));
      await _tap(tester, find.bySemanticsLabel('Menu'));
      await _tap(tester, find.text('Apparence'));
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
