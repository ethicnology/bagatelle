import 'dart:async';
import 'dart:ui' show PictureRecorder;

import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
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

import '../../../packages/sync/test/doubles.dart' show TestRelay;

final _fiat = Pocket.fiat(Currency.eur);

final class _Trip {
  _Trip({
    this.policy = AccountingPolicy.twoPocketFiatPreserved,
    GroupLedgerStore? ledger,
    SyncStore? syncStore,
    Future<PublishResult> Function(GroupId, {bool force})? synchronizeGroup,
    Future<PublishResult> Function(GroupId)? publishGroup,
    RelayConnection Function(Uri) openRelay = RelayConnection.new,
    DateTime Function()? clock,
    SpotQuote? resolveSpot,
    SecretsStore? store,
    bool temporary = false,
  }) : secrets = store ?? InMemorySecretsStore() {
    workspace = GroupWorkspace(
      ledger: ledger ?? MemoryLedgerStore(),
      secrets: secrets,
      keys: BagatelleKeyManager(secrets),
      syncStore: syncStore ?? SyncStore.memory(),
      clock: clock ?? () => DateTime.utc(2026, 6, 13, 12),
      historicalQuote: (_, _) async => null,
      spotQuote:
          resolveSpot ??
          (_) async => demoRate(
            Currency.eur,
            (clock ?? () => DateTime.utc(2026, 6, 13, 12))(),
            spot: true,
          ),
      inviteBase: Uri.https('example.invalid'),
      openRelay: openRelay,
      synchronizeGroup: synchronizeGroup,
      publishGroup: publishGroup,
      temporary: temporary,
    );
  }

  final AccountingPolicy policy;
  final SecretsStore secrets;
  late final GroupWorkspace workspace;
  late final GroupId group;

  Future<void> create({Map<int, int> weights = const {}}) async {
    group = await workspace.create(
      title: 'Séjour Lisbonne',
      members: [
        (name: 'Camille', weight: weights[0] ?? 1),
        (name: 'Jules', weight: weights[1] ?? 1),
        (name: 'Nadia', weight: weights[2] ?? 1),
        (name: 'Théo', weight: weights[3] ?? 1),
      ],
      currency: Currency.eur,
      policy: policy,
    );
  }

  Future<void> expense(
    String title,
    int amount,
    Pocket pocket, {
    int minutesAgo = 0,
    int payer = 0,
    List<int> shares = const [0, 1, 2, 3],
    Map<int, int> weights = const {},
    ExpenseCategory category = ExpenseCategory.food,
    RateSnapshot? rate,
    ExpenseKind kind = ExpenseKind.expense,
  }) async {
    final opening = FieldOpening.fresh(
      fieldId: CommitmentFieldId.label,
      value: title,
    );
    await workspace.append(
      group,
      ExpenseAdded(
        kind: kind,
        pocket: pocket,
        amount: BigInt.from(amount),
        payerId: MemberId('m$payer'),
        participants: [
          for (final share in shares)
            ExpenseShareSpec(
              memberId: MemberId('m$share'),
              weight: weights[share] ?? 1,
            ),
        ],
        occurredAtUtcMinute: workspace.nowMinute - minutesAgo,
        category: category,
        t0Rate: rate,
        labelCommitmentHex: await CommitmentManager.computeCommitmentHex(
          opening,
        ),
      ),
      openings: {CommitmentFieldId.label: opening},
    );
  }

  Future<void> seedLisbon(KitBrightness theme) async {
    await create();
    await workspace.saveUiPreferences(
      brightness: theme.name,
      bitcoinUnit: BitcoinUnit.sats.name,
    );
    const weights = {1: 2};
    await expense(
      'Pastéis de Belém',
      2400,
      _fiat,
      minutesAgo: 5,
      weights: weights,
    );
    await expense(
      'Dîner à la terrasse',
      8600,
      _fiat,
      minutesAgo: 10,
      payer: 1,
      weights: weights,
    );
    await expense(
      'Marché de Campo',
      3250,
      _fiat,
      minutesAgo: 15,
      weights: weights,
      category: ExpenseCategory.groceries,
    );
    await expense(
      'Métro et funiculaire',
      1875,
      _fiat,
      minutesAgo: 1450,
      weights: weights,
      category: ExpenseCategory.transport,
    );
    await expense(
      'Musée de l’azulejo',
      4250,
      _fiat,
      minutesAgo: 1470,
      weights: weights,
      category: ExpenseCategory.activity,
    );
    await expense(
      'Appartement · Alfama',
      19375,
      _fiat,
      minutesAgo: 1490,
      weights: weights,
      category: ExpenseCategory.lodging,
    );
    await expense('Café du port', 2300, Pocket.sats, payer: 1, shares: [0]);
  }

  Future<void> close() async {
    await workspace.dispose();
    await workspace.ledger.close();
    await workspace.syncStore.close();
    secrets.close();
  }
}

final class _LostRepaymentResult implements GroupLedgerStore {
  final _store = MemoryLedgerStore();
  int writes = 0;
  Future<void> Function()? reconciliationRead;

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
    if (writes != 0) await reconciliationRead?.call();
    return _store.readOps(groupId, afterLocalSeq: afterLocalSeq, limit: limit);
  }

  @override
  Future<GroupProjection> project(GroupId id) => _store.project(id);
  @override
  Future<void> append(
    SignedLedgerOp op, {
    Map<CommitmentFieldId, FieldOpening> openings = const {},
    LedgerAppendValidator? validate,
  }) async {
    await _store.append(op, openings: openings, validate: validate);
    if (op.payload is SettlementRecorded && ++writes == 1) {
      throw StateError('Result lost after persistence');
    }
  }
}

class _ReminderIo extends GroupIo {
  final reminders = <String>[];
  final shared = <String>[];

  @override
  Future<void> copy(String text) async => reminders.add(text);

  @override
  Future<void> share(String text, Rect? origin) async => reminders.add(text);

  @override
  Future<bool> shareSummary(String text, Rect? origin) async {
    shared.add(text);
    return false;
  }
}

final class _JoinIo extends GroupIo {
  JoinRequestShareOutcome outcome = JoinRequestShareOutcome.dismissed;
  Completer<JoinRequestShareOutcome>? shareGate;
  String? handed;
  String? copied;

  @override
  Future<void> copy(String text) async => copied = text;

  @override
  Future<JoinRequestShareOutcome> shareJoinRequest(
    String text,
    Rect? origin,
  ) async {
    handed = text;
    return shareGate == null ? outcome : await shareGate!.future;
  }
}

class _DurableFixtureSecrets extends SecretsStore {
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

final class _PrivateReferenceFailures extends _DurableFixtureSecrets {
  int attempts = 0;
  Completer<void>? blockInitial;
  Completer<void>? blockRetry;

  @override
  Future<void> write(String key, Uint8List value) async {
    if (key.contains('/ref/')) {
      attempts++;
      if (attempts == 1 && blockInitial != null) {
        return blockInitial!.future;
      }
      if (attempts <= 2 && blockInitial == null) {
        throw StateError('Private reference store unavailable');
      }
      if (blockRetry case final blocked?) return blocked.future;
    }
    await super.write(key, value);
  }
}

final class _DelayedRelayRead extends _DurableFixtureSecrets {
  GroupId? group;
  final started = Completer<void>();
  final release = Completer<void>();

  @override
  Future<Uint8List?> read(String key) async {
    final snapshot = await super.read(key);
    if (group case final id?
        when key.endsWith('${id.toHex()}/relays') && !started.isCompleted) {
      started.complete();
      await release.future;
    }
    return snapshot;
  }
}

Future<void> _mount(
  WidgetTester tester,
  _Trip trip, {
  GroupId? initialGroup,
  double scale = 1,
  String locale = 'fr',
  bool reduceMotion = true,
  GroupIo io = const GroupIo(),
}) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: Locale(locale),
      localizationsDelegates: BagatelleLocalizations.localizationsDelegates,
      supportedLocales: BagatelleLocalizations.supportedLocales,
      builder: (context, child) => RepaintBoundary(
        key: const ValueKey('real-group-capture'),
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: reduceMotion,
            padding: const EdgeInsets.only(top: 44, bottom: 34),
            viewPadding: const EdgeInsets.only(top: 44, bottom: 34),
          ),
          child: child!,
        ),
      ),
      home: GroupScreen(
        workspace: trip.workspace,
        initialGroup: initialGroup ?? trip.group,
        io: io,
      ),
    ),
  );
  for (var i = 0; i < 100; i++) {
    await tester.pump(const Duration(milliseconds: 16));
    if (find.byType(AdaptiveScaffold).evaluate().isNotEmpty) {
      await tester.pumpAndSettle();
      return;
    }
    await tester.runAsync(
      () async => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
  }
  expect(find.byType(AdaptiveScaffold), findsOneWidget);
}

Future<void> _tearDownTrip(WidgetTester tester, _Trip trip) async {
  await tester.pumpWidget(const SizedBox.shrink());
  var closed = false;
  final closing = trip.close().whenComplete(() => closed = true);
  for (var i = 0; !closed && i < 100; i++) {
    await tester.pump();
    await tester.runAsync(
      () async => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
  }
  expect(closed, isTrue, reason: 'The real workspace closes after unmount');
  await closing;
}

Future<T> _drive<T>(WidgetTester tester, Future<T> pending) async {
  var finished = false;
  final completion = pending.whenComplete(() => finished = true);
  for (var i = 0; !finished && i < 100; i++) {
    await tester.pump(const Duration(milliseconds: 16));
    await tester.runAsync(
      () async => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
  }
  expect(finished, isTrue);
  final result = await completion;
  await tester.pumpAndSettle();
  return result;
}

void _viewport(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = size * 3;
  addTearDown(tester.view.reset);
}

void _expectDisabledPrimary(WidgetTester tester, String label) {
  final text = find.text(label);
  final colors = KitTheme.colorsOf(tester.element(text));
  final box =
      tester
              .widget<DecoratedBox>(
                find
                    .ancestor(of: text, matching: find.byType(DecoratedBox))
                    .first,
              )
              .decoration
          as BoxDecoration;
  expect(box.color, colors.ink.withValues(alpha: .09));
  expect(box.border, isNull);
  expect(tester.widget<Text>(text).style?.color, colors.secondary);
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _awaitWidget(WidgetTester tester, Finder target) async {
  for (var i = 0; i < 100 && target.evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 16));
    await tester.runAsync(
      () async => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
  }
  expect(target, findsOneWidget);
  await tester.pumpAndSettle();
}

Future<void> _capture(String name, {Rect? redact}) async {
  const root = String.fromEnvironment('UX_CAPTURE_ROOT');
  if (root.isEmpty) return;
  final boundary = find.byKey(const ValueKey('real-group-capture'));
  final image = (await TestAsyncUtils.guard(() async {
    final render =
        boundary.evaluate().single.renderObject! as RenderRepaintBoundary;
    return render.toImageSync(pixelRatio: 3);
  }));
  try {
    if (redact == null) {
      await expectLater(image, matchesGoldenFile('$root/$name.png'));
    } else {
      final recorder = PictureRecorder();
      Canvas(recorder)
        ..drawImage(image, Offset.zero, Paint())
        ..scale(3)
        ..drawRect(redact.inflate(2), Paint()..color = const Color(0xFF8E897D));
      // The real group capability exists only in the disposable test journal.
      // The exported comparison never contains its encoded QR.
      final picture = recorder.endRecording();
      final pixelSafe = picture.toImageSync(image.width, image.height);
      try {
        await expectLater(pixelSafe, matchesGoldenFile('$root/$name.png'));
      } finally {
        pixelSafe.dispose();
        picture.dispose();
      }
    }
  } finally {
    image.dispose();
  }
}

Finder _section(KitTab tab) => find.byKey(
  PageStorageKey(tab == KitTab.expenses ? 'expenses-mobile' : 'balances'),
);

Future<void> _openFiatRepayment(WidgetTester tester) async {
  await _tap(tester, find.text('Soldes'));
  await _tap(tester, find.text('Nadia te doit'));
  await _tap(tester, find.text('Détails / Bitcoin'));
  await _awaitWidget(tester, find.byType(KitSettlementRecordSheet));
}

void main() {
  for (final replacing in [false, true]) {
    testWidgets(
      'repayment quote expiry with fake time (reconciling=$replacing)',
      (tester) async {
        _viewport(tester, const Size(390, 844));
        final clock = tester.binding.clock;
        final start = clock.now();
        DateTime now() =>
            DateTime.utc(2026, 6, 13, 12).add(clock.now().difference(start));
        final first = demoRate(Currency.eur, now(), spot: true);
        RateSnapshot? spot = first;
        var reply = Future<RateSnapshot?>.value();
        var requests = 0;
        final trip = (await tester.runAsync(() async {
          final trip = _Trip(
            clock: now,
            resolveSpot: (_) async {
              requests++;
              return await reply ?? spot;
            },
          );
          await trip.create();
          await trip.expense('Train', 7950, _fiat, shares: [2]);
          return trip;
        }))!;
        try {
          await _mount(tester, trip);
          final form = find.byType(KitSettlementRecordSheet);
          KitSettlementRecordSheet sheet() =>
              tester.widget<KitSettlementRecordSheet>(form);
          BigInt? sats() => sheet().nowQuote?.exactUnits;
          if (replacing) {
            final transfer = trip.workspace
                .transfers(
                  await _drive(tester, trip.workspace.project(trip.group)),
                  _fiat,
                )
                .single;
            final draft = SettlementCubit(trip.workspace, trip.group);
            try {
              await _drive(tester, draft.convert(true, _fiat));
              expect(
                await _drive(
                  tester,
                  draft.record(
                    transfer,
                    BigInt.from(2000),
                    null,
                    pending: true,
                  ),
                ),
                isTrue,
              );
            } finally {
              await draft.close();
            }
            await _drive(
              tester,
              trip.expense('Change in debt', 100, _fiat, payer: 2, shares: [0]),
            );
            expect(
              await _drive(tester, trip.workspace.pendingRepayment.flush()),
              isFalse,
            );
            await _tap(
              tester,
              find.text('Vérifier le remboursement').hitTestable(),
            );
            await _awaitWidget(tester, form);
            final originalSats = first.fiatMinorToSatsExact(
              BigInt.from(2000),
              fiatDecimals: 2,
            );
            expect(sats(), originalSats);
            expect(
              find.descendant(
                of: find.byType(KitFormattedAmount),
                matching: find.textContaining('cours convenu'),
              ),
              findsOneWidget,
            );
            expect(find.text('sats · cours convenu'), findsOneWidget);
            final before = requests;
            await tester.pump(const Duration(minutes: 31));
            expect(sats(), originalSats);
            expect(requests, before);
          } else {
            await _openFiatRepayment(tester);
            sheet().onUseBitcoin!(true);
            await tester.pumpAndSettle();
            expect(sats(), isNotNull);
            expect(sheet().canRecord, isTrue);
            await tester.pump(const Duration(minutes: 31));
            expect(sats(), isNull);
            expect(sheet().canRecord, isFalse);
          }

          final refreshed = demoRate(Currency.eur, now(), spot: false);
          spot = refreshed;
          final amount = sheet().amountController!;
          void change(String input) {
            amount.text = input;
            sheet().onAmountChanged!(input);
          }

          final before = requests;
          change('15,00');
          await tester.pumpAndSettle();
          expect(requests, before + 1);
          expect(
            sats(),
            refreshed.fiatMinorToSatsExact(BigInt.from(1500), fiatDecimals: 2),
          );
          await tester.pump(const Duration(minutes: 31));
          expect(sats(), isNull);
          expect(sheet().canRecord, isFalse);

          final slow = Completer<RateSnapshot?>();
          reply = slow.future;
          change('14,00');
          await tester.pump();
          expect(sats(), isNull);
          expect(sheet().canRecord, isFalse);
          reply = Future<RateSnapshot?>.value();
          spot = null;
          change('13,00');
          await tester.pumpAndSettle();
          expect(sats(), isNull);
          final latest = demoRate(Currency.eur, now(), spot: true);
          slow.complete(latest);
          await tester.pumpAndSettle();
          expect(sats(), isNull);
          expect(sheet().canRecord, isFalse);
          expect(sheet().recordStatus, 'Taux actuel indisponible.');

          spot = latest;
          change('12,00');
          await tester.pumpAndSettle();
          expect(sats(), isNotNull);
          if (replacing) {
            spot = null;
            final before = requests;
            change('20,00');
            await tester.pumpAndSettle();
            expect(
              sats(),
              first.fiatMinorToSatsExact(BigInt.from(2000), fiatDecimals: 2),
            );
            expect(requests, before);
            expect(sheet().quoteLocked, isTrue);
          }
          sheet().onUseBitcoin!(false);
          await tester.pumpAndSettle();
          expect(sats(), isNull);
          expect(sheet().useBitcoin, isFalse);
        } finally {
          await _tearDownTrip(tester, trip);
        }
      },
    );
  }

  testWidgets(
    'an exact fiat amount exceeding the sats range cannot be recorded',
    (tester) async {
      _viewport(tester, const Size(390, 844));
      final trip = (await tester.runAsync(() async {
        final trip = _Trip();
        await trip.create();
        await trip.expense('Train', 7950, _fiat, shares: [2]);
        return trip;
      }))!;
      try {
        await _mount(tester, trip);
        await _openFiatRepayment(tester);
        final form = find.byType(KitSettlementRecordSheet);
        final sheet = tester.widget<KitSettlementRecordSheet>(form);
        sheet.onUseBitcoin!(true);
        await tester.pumpAndSettle();
        const huge = '10000000000000000';
        sheet.amountController!.text = huge;
        sheet.onAmountChanged!(huge);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          find.text('Le montant converti en sats dépasse la limite.'),
          findsOneWidget,
        );
        expect(
          tester.widget<KitSettlementRecordSheet>(form).canRecord,
          isFalse,
        );
      } finally {
        await _tearDownTrip(tester, trip);
      }
    },
  );

  testWidgets(
    'an open readable group keeps the degraded storage notice visible',
    (tester) async {
      _viewport(tester, const Size(390, 844));
      var failOriginWrite = false;
      final trip = (await tester.runAsync(() async {
        final trip = _Trip(
          syncStore: SyncStore.memory(
            persist: (values) async {
              if (failOriginWrite &&
                  values.keys.any((key) => key.startsWith('local-writes/'))) {
                throw StateError('Synthetic origin write failure');
              }
            },
          ),
        );
        await trip.create();
        await trip.expense('Train', 7950, _fiat);
        return trip;
      }))!;
      try {
        await _mount(tester, trip);
        final notice = find.text('Lecture seule — stockage indisponible');
        expect(notice, findsNothing);
        failOriginWrite = true;
        await _drive(
          tester,
          expectLater(trip.expense('Bus', 100, _fiat), throwsStateError),
        );
        expect(trip.workspace.groupDegraded(trip.group), isTrue);
        await _awaitWidget(tester, notice);
        await tester.pump(const Duration(seconds: 10));
        expect(notice, findsOneWidget);
        expect(find.text('Train'), findsOneWidget);
        expect(find.text('Bus'), findsNothing);
      } finally {
        await _tearDownTrip(tester, trip);
      }
    },
  );

  for (final (locale, self, other) in [
    ('fr', 'Ajouté par toi', 'Ajouté par Camille'),
    ('en', 'Added by you', 'Added by Camille'),
    ('es', 'Añadido por ti', 'Añadido por Camille'),
    ('ru', 'Добавлено тобой', 'Добавлено: Camille'),
    ('uk', 'Додано тобою', 'Додано: Camille'),
    ('hy', 'Ավելացրել ես դու', 'Ավելացրել է Camille'),
  ]) {
    testWidgets(
      'expense detail preserves creator and payer at 320/200% ($locale)',
      (tester) async {
        _viewport(tester, const Size(320, 844));
        final (host, guest) = (await tester.runAsync(() async {
          final host = _Trip();
          await host.create();
          await host.expense('Train', 1000, _fiat, payer: 1);
          final guest = _Trip();
          guest.group = await guest.workspace.join(
            (await host.workspace.inviteLink(host.group)).toString(),
          );
          await guest.workspace.ledger.merge(
            (await host.workspace.ledger.readOps(host.group))
                .map((row) => row.entry),
          );
          await guest.workspace.claim(guest.group, MemberId('m1'));
          final root = (await guest.workspace.project(guest.group))
              .expenses
              .single;
          final opening = FieldOpening.fresh(
            fieldId: CommitmentFieldId.label,
            value: 'Train',
          );
          await guest.workspace.append(
            guest.group,
            ExpenseUpdated(
              targetExpenseOpId: root.rootOpId,
              replacesOpId: root.effectiveOpId,
              kind: root.expense.kind,
              pocket: root.expense.pocket,
              amount: root.expense.amount,
              payerId: root.expense.payerId,
              participants: root.expense.participants,
              occurredAtUtcMinute: root.expense.occurredAtUtcMinute,
              labelCommitmentHex: await CommitmentManager.computeCommitmentHex(
                opening,
              ),
            ),
            openings: {CommitmentFieldId.label: opening},
          );
          await host.workspace.ledger.merge(
            (await guest.workspace.ledger.readOps(guest.group))
                .map((row) => row.entry),
          );
          return (host, guest);
        }))!;
        final semantics = tester.ensureSemantics();
        try {
          for (final (viewer, actor) in [(host, self), (guest, other)]) {
            await tester.pumpWidget(const SizedBox.shrink());
            await _mount(tester, viewer, scale: 2, locale: locale);
            final t = BagatelleLocalizations.of(
              tester.element(find.byType(GroupScreen)),
            )!;
            final payer = identical(viewer, guest)
                ? t.paidByYou
                : KitStrings.forLocale(Locale(locale)).paidBy('Jules');
            await _tap(tester, find.text('Train').first);
            final sheet = find.byWidgetPredicate(
              (w) => w is KitSheetHeader && w.title == t.expenseDetail,
            );
            expect(sheet, findsOneWidget);
            final creator = find.text(actor);
            expect(creator, findsOneWidget);
            expect(find.bySemanticsLabel(actor), findsOneWidget);
            expect(find.text(payer), findsWidgets);
            expect(tester.takeException(), isNull);
          }
        } finally {
          semantics.dispose();
          await _tearDownTrip(tester, guest);
          await _tearDownTrip(tester, host);
        }
      },
    );
  }

  testWidgets(
    'hiding pushes dirty A once and resuming B recovers later writes',
    (tester) async {
      _viewport(tester, const Size(390, 844));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      final aRelay = TestRelay('background-publish-a');
      final bRelay = TestRelay('background-publish-b');
      final (trip, b) = (await tester.runAsync(() async {
        final trip = _Trip(
          clock: tester.binding.clock.now,
          openRelay: (uri) => (uri == aRelay.uri ? aRelay : bRelay).connect(),
        );
        await trip.create();
        await trip.workspace.configureRelays(trip.group, [aRelay.uri]);
        await trip.workspace.synchronize(trip.group);
        final b = await trip.workspace.create(
          title: 'Visible trip B',
          members: [(name: 'Camille', weight: 1)],
          currency: Currency.eur,
          policy: AccountingPolicy.twoPocketFiatPreserved,
        );
        await trip.workspace.configureRelays(b, [bRelay.uri]);
        await trip.workspace.synchronize(b);
        return (trip, b);
      }))!;
      int manifests() => aRelay.accepted
          .where((event) => event.tag('d') == manifestDTag)
          .length;
      Future<void> settleSharing() async {
        for (var i = 0; i < 35; i++) {
          await tester.pump(const Duration(milliseconds: 100));
          if (await _drive(tester, trip.workspace.shareState(trip.group)) ==
              GroupShareState.noUnsharedLocalWrites) {
            return;
          }
        }
        expect(
          await _drive(tester, trip.workspace.shareState(trip.group)),
          GroupShareState.noUnsharedLocalWrites,
        );
      }

      try {
        await _mount(tester, trip, initialGroup: b);
        await tester.pump(const Duration(seconds: 3));
        final before = manifests();
        aRelay.queries.clear();
        final discoveryB = bRelay.queries.length;
        await _drive(tester, trip.expense('Before hiding', 500, _fiat));
        expect(manifests(), before);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await settleSharing();
        expect(manifests(), before + 1);
        await _drive(tester, trip.expense('While hidden', 700, _fiat));
        await tester.pump(const Duration(seconds: 40));
        expect(manifests(), before + 1);
        expect(bRelay.queries.length, discoveryB);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await settleSharing();
        expect(manifests(), before + 2);
        expect(
          aRelay.queries.where((query) => query['limit'] == 1024),
          isEmpty,
        );
        expect(
          find.bySemanticsLabel('Groupe Visible trip B. Changer de groupe'),
          findsOneWidget,
        );
      } finally {
        await _tearDownTrip(tester, trip);
      }
    },
  );

  testWidgets('foreground polling pauses, resumes once and joins manual sync', (
    tester,
  ) async {
    _viewport(tester, const Size(390, 844));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    final calls = <(GroupId, bool)>[];
    Completer<PublishResult>? gate;
    final (trip, other) = (await tester.runAsync(() async {
      final trip = _Trip(
        publishGroup: (_) async => PublishResult.unchanged,
        synchronizeGroup: (group, {bool force = false}) async {
          calls.add((group, force));
          return gate?.future ?? PublishResult.unchanged;
        },
      );
      await trip.create();
      final other = await trip.workspace.create(
        title: 'Non-visible group',
        members: [(name: 'Camille', weight: 1)],
        currency: Currency.eur,
        policy: AccountingPolicy.twoPocketFiatPreserved,
      );
      final relay = Uri.parse('wss://127.0.0.1:1');
      await trip.workspace.configureRelays(trip.group, [relay]);
      await trip.workspace.configureRelays(other, [relay]);
      return (trip, other);
    }))!;
    try {
      await _mount(tester, trip);
      expect(calls, [(trip.group, false)], reason: 'Pull immediately on open');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await _drive(tester, trip.workspace.activate(other));
      await _drive(tester, trip.workspace.activate(trip.group));
      await tester.pump(const Duration(seconds: 50));
      expect(calls, [
        (trip.group, false),
      ], reason: 'No automatic pull while hidden');

      gate = Completer<PublishResult>();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(calls, [(trip.group, false), (trip.group, false)]);
      final manual = trip.workspace.synchronize(trip.group, force: true);
      await tester.pump(const Duration(seconds: 18));
      expect(
        calls,
        hasLength(2),
        reason: 'Manual sync joins the in-flight poll',
      );
      gate.complete(PublishResult.unchanged);
      gate = null;
      expect(await _drive(tester, manual), PublishResult.unchanged);
      await tester.pump(const Duration(seconds: 16));
      expect(
        calls,
        List.filled(3, (trip.group, false)),
        reason: 'One polling timer',
      );
    } finally {
      gate?.complete(PublishResult.unchanged);
      await _tearDownTrip(tester, trip);
    }
  });

  testWidgets('an open group receives a relay publication within 20 seconds', (
    tester,
  ) async {
    _viewport(tester, const Size(390, 844));
    final clock = tester.binding.clock;
    final relay = TestRelay('foreground-poll');
    _Trip trip() => _Trip(openRelay: (_) => relay.connect(), clock: clock.now);
    final (sender, receiver) = (await tester.runAsync(() async {
      final sender = trip();
      await sender.create();
      final receiver = trip();
      receiver.group = await receiver.workspace.join(
        (await sender.workspace.inviteLink(sender.group)).fragment,
      );
      await receiver.workspace.claim(receiver.group, MemberId('m1'));
      await receiver.workspace.configureRelays(receiver.group, [relay.uri]);
      return (sender, receiver);
    }))!;
    try {
      await _mount(tester, receiver);
      for (var i = 0; i < 120 && relay.queries.isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 8)),
        );
      }
      expect(relay.queries, isNotEmpty, reason: 'Opening schedules a pull');

      const title = 'Automatically received expense';
      await tester.runAsync(() async {
        await sender.expense(title, 1234, _fiat);
        await sender.workspace.configureRelays(sender.group, [relay.uri]);
      });
      expect(
        await _drive(tester, sender.workspace.synchronize(sender.group)),
        PublishResult.advertised,
      );
      final started = clock.now();
      for (var i = 0; i < 55 && find.text(title).evaluate().isEmpty; i++) {
        await tester.pump(const Duration(seconds: 1));
        for (var j = 0; j < 5; j++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 6)),
          );
          await tester.pump();
        }
      }
      final observed = clock.now().difference(started);
      expect(find.text(title), findsOneWidget);
      debugPrint('Test relay: publication to visible expense in $observed');
      expect(observed, lessThanOrEqualTo(const Duration(seconds: 20)));
    } finally {
      await _tearDownTrip(tester, receiver);
      await _drive(tester, sender.close());
    }
  });

  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader('packages/kit/GolosText')
          ..addFont(rootBundle.load('packages/kit/assets/fonts/GolosText.ttf')))
        .load();
  });

  test(
    'closing hands a stalled initial private reference to the final retry',
    () async {
      final gate = Completer<void>();
      final secrets = _PrivateReferenceFailures()..blockInitial = gate;
      final trip = _Trip(store: secrets);
      final workspace = trip.workspace;
      await trip.create();
      await trip.expense('Train', 7950, _fiat, shares: [2]);
      final cubit = SettlementCubit(workspace, trip.group);
      final projection = await workspace.project(trip.group);
      expect(
        await cubit.record(
          workspace.transfers(projection, _fiat).single,
          BigInt.from(1200),
          KitEvidenceInput(
            kind: KitEvidenceKind.onChainReference,
            text: 'ab' * 32,
          ),
          pending: true,
        ),
        isTrue,
      );
      final closing = workspace.dispose();
      try {
        await closing.timeout(const Duration(seconds: 3));
        expect(secrets.attempts, 2);
        final op = (await workspace.ledger.readOps(trip.group))
            .singleWhere((row) => row.op.payload is SettlementRecorded)
            .op;
        expect(
          await workspace.privateReference(trip.group, op.opId),
          'ab' * 32,
        );
      } finally {
        gate.complete();
        await closing;
        await cubit.close();
        await workspace.ledger.close();
        await workspace.syncStore.close();
        secrets.close();
      }
    },
  );

  for (final stalled in [false, true]) {
    test(
      'orderly shutdown retries a counted private reference once (stalled: $stalled)',
      () async {
        final secrets = _PrivateReferenceFailures()
          ..blockRetry = stalled ? Completer<void>() : null;
        final trip = _Trip(store: secrets);
        final workspace = trip.workspace;
        await trip.create();
        await trip.expense('Train', 7950, _fiat, shares: [2]);
        final projection = await workspace.project(trip.group);
        final cubit = SettlementCubit(workspace, trip.group);
        addTearDown(() async {
          await cubit.close();
          if (secrets.blockRetry case final gate? when !gate.isCompleted) {
            gate.complete();
          }
          await workspace.ledger.close();
          await workspace.syncStore.close();
          secrets.close();
        });
        expect(
          await cubit.record(
            workspace.transfers(projection, _fiat).single,
            BigInt.from(1200),
            KitEvidenceInput(
              kind: KitEvidenceKind.onChainReference,
              text: 'ab' * 32,
            ),
            pending: true,
          ),
          isTrue,
        );
        expect(await workspace.pendingRepayment.flush(), isTrue);
        expect(secrets.attempts, 2);
        final rows = await workspace.ledger.readOps(trip.group);
        final op = rows
            .singleWhere((row) => row.op.payload is SettlementRecorded)
            .op;
        await workspace.dispose().timeout(const Duration(seconds: 3));
        expect(secrets.attempts, 3);
        expect(
          await workspace.privateReference(trip.group, op.opId),
          stalled ? isNull : 'ab' * 32,
        );
        expect(
          (await workspace.ledger.readOps(trip.group))
              .map((row) => row.op.opId),
          rows.map((row) => row.op.opId),
        );
      },
    );
  }

  testWidgets(
    'a private reference failure survives group switching and retries without appending',
    (tester) async {
      _viewport(tester, const Size(390, 844));
      final (secrets, trip) = (await tester.runAsync(() async {
        final secrets = _PrivateReferenceFailures();
        final trip = _Trip(store: secrets);
        await trip.create();
        await trip.expense('Train', 7950, _fiat, shares: [2]);
        await trip.workspace.create(
          title: 'Autre séjour',
          members: [(name: 'Camille', weight: 1), (name: 'Sam', weight: 1)],
          currency: Currency.eur,
          policy: AccountingPolicy.twoPocketFiatPreserved,
        );
        return (secrets, trip);
      }))!;
      try {
        await _mount(tester, trip);
        await _tap(tester, find.text('Séjour Lisbonne').first);
        await _tap(tester, find.text('Autre séjour'));
        await _awaitWidget(tester, find.text('Autre séjour'));
        final cubit = SettlementCubit(trip.workspace, trip.group);
        addTearDown(cubit.close);
        final reference = 'ab' * 32;
        expect(
          await _drive(tester, () async {
            final projection = await trip.workspace.project(trip.group);
            final transfer = trip.workspace.transfers(projection, _fiat).single;
            return cubit.record(
              transfer,
              BigInt.from(1200),
              KitEvidenceInput(
                kind: KitEvidenceKind.onChainReference,
                text: reference,
              ),
              pending: true,
            );
          }()),
          isTrue,
        );
        expect(
          await _drive(tester, trip.workspace.pendingRepayment.flush()),
          isTrue,
        );
        expect(secrets.attempts, 2);
        final retry = find.text('Réessayer');
        expect(retry, findsNothing);
        final rows = await _drive(
          tester,
          trip.workspace.ledger.readOps(trip.group),
        );
        final written = rows
            .singleWhere((row) => row.op.payload is SettlementRecorded)
            .op;
        expect(
          await _drive(
            tester,
            trip.workspace.privateReference(trip.group, written.opId),
          ),
          isNull,
        );
        await _tap(tester, find.text('Autre séjour').first);
        await _tap(tester, find.text('Séjour Lisbonne'));
        await _awaitWidget(tester, retry.hitTestable());
        await _tap(tester, retry);
        for (var i = 0; i < 60 && retry.evaluate().isNotEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 16));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)),
          );
        }
        expect(retry, findsNothing);
        expect(secrets.attempts, 3);
        expect(
          await _drive(
            tester,
            trip.workspace.privateReference(trip.group, written.opId),
          ),
          reference,
        );
        final after = await _drive(
          tester,
          trip.workspace.ledger.readOps(trip.group),
        );
        expect(after.map((row) => row.op.opId), rows.map((row) => row.op.opId));
      } finally {
        await _tearDownTrip(tester, trip);
      }
    },
  );

  testWidgets(
    'normal motion shows a single-line pending banner and a shrinking progress rule',
    (tester) async {
      _viewport(tester, const Size(390, 844));
      final trip = (await tester.runAsync(() async {
        final trip = _Trip();
        await trip.create();
        await trip.expense('Train', 7950, _fiat, shares: [2]);
        return trip;
      }))!;
      try {
        await _mount(tester, trip, reduceMotion: false);
        final cubit = SettlementCubit(trip.workspace, trip.group)
          ..setOverpaymentConfirmed(true);
        addTearDown(cubit.close);
        final staged = await tester.runAsync(() async {
          final current = await trip.workspace.project(trip.group);
          return cubit.record(
            trip.workspace.transfers(current, _fiat).single,
            BigInt.from(9500),
            null,
            pending: true,
          );
        });
        expect(staged, isTrue);
        await tester.pump(const Duration(milliseconds: 200));
        final summary = find.text('95,00\u00a0€ reçus de Nadia · En attente');
        final paragraph = tester.renderObject<RenderParagraph>(summary);
        final text = tester.widget<Text>(summary).data!;
        final lines = paragraph.getBoxesForSelection(
          TextSelection(baseOffset: 0, extentOffset: text.length),
        );
        expect(lines.map((box) => box.top).toSet(), hasLength(1));
        expect(find.textContaining('max. 8'), findsNothing);
        final progress = find.byKey(const ValueKey('kit-repayment-progress'));
        final width = tester.getSize(progress).width;
        await tester.pump(const Duration(milliseconds: 650));
        expect(tester.getSize(progress).width, lessThan(width));
        await _capture('settlement-undo-normal-390');
        await tester.tap(find.bySemanticsLabel('Ajouter une dépense'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(progress.hitTestable(), findsOneWidget);
        await _capture('undo-in-expense-normal-390');
        await tester.tap(find.text('Annuler l’enregistrement'));
        await tester.pump();
      } finally {
        await _tearDownTrip(tester, trip);
      }
    },
  );

  for (final (size, scale) in [
    (const Size(390, 844), 1.0),
    (const Size(320, 640), 2.0),
  ]) {
    testWidgets(
      'pending banner survives group switch and stays above expense at ${size.width.toInt()} dp',
      (tester) async {
        _viewport(tester, size);
        final trip = (await tester.runAsync(() async {
          final trip = _Trip();
          await trip.create();
          await trip.expense('Train', 7950, _fiat, shares: [2]);
          await trip.workspace.create(
            title: 'Autre séjour',
            members: [(name: 'Camille', weight: 1), (name: 'Nadia', weight: 1)],
            currency: Currency.eur,
            policy: AccountingPolicy.twoPocketFiatPreserved,
          );
          return trip;
        }))!;
        final semantics = tester.ensureSemantics();
        try {
          await _mount(tester, trip, scale: scale);
          final projection = await _drive(
            tester,
            trip.workspace.project(trip.group),
          );
          final form = SettlementCubit(trip.workspace, trip.group);
          addTearDown(form.close);
          form.setOverpaymentConfirmed(true);
          final staged = await _drive(
            tester,
            form.record(
              trip.workspace.transfers(projection, _fiat).single,
              BigInt.from(9500),
              null,
              pending: true,
            ),
          );
          expect(staged, isTrue);
          final undo = find.text('Annuler l’enregistrement');
          final liveBanner = find.descendant(
            of: find.byType(KitPendingRepaymentBanner),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Semantics && widget.properties.liveRegion == true,
            ),
          );
          expect(undo.hitTestable(), findsOneWidget);
          expect(liveBanner, findsOneWidget);
          expect(
            find.text('95,00\u00a0€ reçus de Nadia · En attente'),
            findsOneWidget,
          );
          expect(
            find.text('Séjour Lisbonne'),
            findsOneWidget,
            reason: 'Do not repeat the current group in the banner.',
          );
          await _capture('settlement-undo-${size.width.toInt()}');
          await _tap(tester, find.text('Séjour Lisbonne').first);
          final otherGroup = find.widgetWithText(KitSummaryRow, 'Autre séjour');
          await tester.scrollUntilVisible(
            otherGroup,
            80,
            scrollable: find.byType(Scrollable).last,
          );
          await _awaitWidget(tester, otherGroup.hitTestable());
          await _tap(tester, otherGroup.hitTestable());
          await _awaitWidget(tester, find.text('Autre séjour'));
          final draft = trip.workspace.pendingRepayment.active!;
          expect(draft.group, trip.group);
          await _tap(tester, find.bySemanticsLabel('Ajouter une dépense'));
          final amount = find.byKey(
            const ValueKey('kit-mobile-amount-control'),
          );
          expect(undo.hitTestable(), findsOneWidget);
          expect(
            liveBanner,
            findsNothing,
            reason: 'Moving the same draft does not announce it again',
          );
          expect(amount.hitTestable(), findsOneWidget);
          expect(
            tester.getBottomLeft(undo.hitTestable()).dy,
            lessThan(tester.getTopLeft(amount).dy),
          );
          expect(
            find.textContaining(RegExp(r'max\. 8\ss')).hitTestable(),
            findsOneWidget,
          );
          expect(find.text('Séjour Lisbonne').hitTestable(), findsOneWidget);
          expect(
            find.text('Saisis un montant supérieur à zéro.').hitTestable(),
            findsOneWidget,
          );
          final submit = find.descendant(
            of: find.byType(KitKineticKeypadSheet),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Semantics &&
                  (widget.properties.label?.startsWith('Ajouter') ?? false),
            ),
          );
          expect(tester.widget<Semantics>(submit).properties.enabled, isFalse);
          _expectDisabledPrimary(tester, 'Ajouter');
          await _capture('undo-in-expense-${size.width.toInt()}');
          await _tap(tester, undo.hitTestable());
          expect(trip.workspace.pendingRepayment.active, isNull);
          expect(
            (await _drive(
              tester,
              trip.workspace.project(trip.group),
            )).settlements,
            isEmpty,
          );
          expect(draft.status, PendingRepaymentStatus.undone);
          expect(tester.takeException(), isNull);
        } finally {
          semantics.dispose();
          await _tearDownTrip(tester, trip);
        }
      },
    );
  }

  testWidgets(
    'exact split counts entered shares before fiat-to-sats rounding',
    (tester) async {
      _viewport(tester, const Size(390, 844));
      final trip = (await tester.runAsync(() async {
        final trip = _Trip(policy: AccountingPolicy.satsStandardAtT0);
        await trip.create();
        final time = trip.workspace.clock();
        final opening = FieldOpening.fresh(
          fieldId: CommitmentFieldId.label,
          value: 'Deux centimes',
        );
        final euroParity = RateSnapshot(
          btcUsdLeg: RateLeg(
            pair: 'BTC/USD',
            rate: Decimal.fromInt(2000000),
            source: 'test',
            observedAtUtc: time,
          ),
          forexLeg: RateLeg(
            pair: 'USD/EUR',
            rate: Decimal.one,
            source: 'test',
            observedAtUtc: time,
          ),
          observedAtUtc: time,
          finality: RateFinality.finalized,
        );
        await trip.workspace.append(
          trip.group,
          ExpenseAdded(
            kind: ExpenseKind.expense,
            pocket: _fiat,
            amount: BigInt.two,
            payerId: MemberId('m0'),
            occurredAtUtcMinute: trip.workspace.nowMinute,
            participants: [
              ExpenseShareSpec(
                memberId: MemberId('m0'),
                exactShareOverride: BigInt.one,
              ),
              ExpenseShareSpec(
                memberId: MemberId('m1'),
                exactShareOverride: BigInt.one,
              ),
            ],
            t0Rate: euroParity,
            labelCommitmentHex: await CommitmentManager.computeCommitmentHex(
              opening,
            ),
          ),
          openings: {CommitmentFieldId.label: opening},
        );
        return trip;
      }))!;
      try {
        await _mount(tester, trip);
        await _tap(tester, find.text('Deux centimes'));
        await _tap(tester, find.text('Modifier'));
        final form = find.byType(KitKineticKeypadSheet);
        await _awaitWidget(tester, form);
        final draft = tester.widget<KitKineticKeypadSheet>(form);
        expect(
          draft.participantShares!.values.where(
            (amount) => amount.exactUnits! > BigInt.zero,
          ),
          hasLength(1),
        );
        expect(draft.mobile!.split, 'Pour 2');
      } finally {
        await _tearDownTrip(tester, trip);
      }
    },
  );

  for (final theme in KitBrightness.values) {
    testWidgets(
      '${theme.name} repayment confirms the exact excess before group recalculation',
      (tester) async {
        _viewport(tester, const Size(390, 844));
        final trip = (await tester.runAsync(() async {
          final trip = _Trip();
          await trip.create();
          await trip.workspace.saveUiPreferences(
            brightness: theme.name,
            bitcoinUnit: 'sats',
          );
          await trip.expense('Train', 7950, _fiat, shares: [2]);
          return trip;
        }))!;
        try {
          await _mount(tester, trip);
          await _tap(tester, find.text('Soldes'));
          await _tap(tester, find.text('Nadia te doit'));
          await _tap(tester, find.text('Détails / Bitcoin'));
          final sheet = find.byType(KitSettlementRecordSheet);
          await _awaitWidget(tester, sheet);
          expect(
            tester.getTopLeft(find.text('Justificatif de paiement')).dx,
            closeTo(16, 0.5),
          );
          await _capture('settlement-confirm-${theme.name}');
          await tester.enterText(
            find
                .descendant(of: sheet, matching: find.byType(EditableText))
                .first,
            '95,00',
          );
          await tester.testTextInput.receiveAction(TextInputAction.done);
          await tester.pumpAndSettle();
          final submit = find.widgetWithText(
            KitTextControl,
            'Enregistrer le remboursement',
          );
          expect(tester.widget<KitTextControl>(submit).onTap, isNull);
          _expectDisabledPrimary(tester, 'Enregistrer le remboursement');
          expect(
            find.textContaining(
              '15,50\u00a0€, avant recalcul des dettes du groupe',
            ),
            findsOneWidget,
          );
          await _capture('settlement-overpayment-${theme.name}');
          final consent = find.textContaining(
            RegExp(r'Confirmer 15,50\s€ de trop'),
          );
          await tester.ensureVisible(consent);
          await tester.pumpAndSettle();
          await _tap(tester, consent);
          expect(tester.widget<KitTextControl>(submit).onTap, isNotNull);
          await _tap(tester, submit);
          await _awaitWidget(tester, find.textContaining('· En attente'));
          expect(
            (await _drive(
              tester,
              trip.workspace.project(trip.group),
            )).settlements,
            isEmpty,
          );
          expect(
            trip.workspace.pendingRepayment.active!.record.amountDischarged,
            BigInt.from(9500),
          );
        } finally {
          await _tearDownTrip(tester, trip);
        }
      },
    );
  }

  for (final scenario in [
    'delayed lookup',
    'failed lookup',
    'stalled lookup',
    'shutdown',
  ]) {
    test(
      'lost repayment result keeps one signed write and its private reference: $scenario',
      () async {
        final store = _LostRepaymentResult();
        final trip = _Trip(ledger: store);
        var closed = false;
        addTearDown(() async {
          if (!closed) await trip.workspace.dispose();
          await trip.workspace.ledger.close();
          await trip.workspace.syncStore.close();
          trip.secrets.close();
        });
        await trip.create();
        await trip.expense('Train', 7950, _fiat, shares: [2]);
        final projection = await trip.workspace.project(trip.group);
        final transfer = trip.workspace.transfers(projection, _fiat).single;
        final cubit = SettlementCubit(trip.workspace, trip.group);
        addTearDown(cubit.close);
        final owner = trip.workspace.pendingRepayment;
        final reference = 'ab' * 32;
        expect(
          await cubit.record(
            transfer,
            transfer.amount,
            KitEvidenceInput(
              kind: KitEvidenceKind.onChainReference,
              text: reference,
            ),
            pending: true,
          ),
          isTrue,
        );
        final draft = owner.active!;
        switch (scenario) {
          case 'delayed lookup':
            final entered = Completer<void>();
            final release = Completer<void>();
            store.reconciliationRead = () async {
              if (entered.isCompleted) return;
              entered.complete();
              await release.future;
            };
            final writing = owner.flush();
            try {
              final checking = await Future.any([
                entered.future.then((_) => true),
                writing.then((_) => false),
              ]);
              expect(checking, isTrue);
              expect(draft.status.name, 'checking');
              expect(owner.undo(draft), isFalse);
            } finally {
              release.complete();
            }
            expect(await writing, isTrue);
          case 'failed lookup':
            store.reconciliationRead = () async =>
                throw StateError('Journal not readable');
            expect(await owner.flush(), isFalse);
            expect(draft.status.name, 'uncertain');
            expect(owner.undo(draft), isFalse);
            store.reconciliationRead = null;
            expect(await owner.flush(), isTrue);
          case 'stalled lookup':
            final release = Completer<void>();
            final returned = Completer<void>();
            store.reconciliationRead = () async {
              await release.future;
              returned.complete();
            };
            try {
              expect(
                await owner.flush().timeout(const Duration(seconds: 3)),
                isFalse,
              );
              expect(draft.status, PendingRepaymentStatus.uncertain);
              expect(owner.undo(draft), isFalse);
              store.reconciliationRead = null;
              expect(await owner.flush(), isTrue);
            } finally {
              release.complete();
            }
            await returned.future;
            expect(draft.status, PendingRepaymentStatus.posted);
          case 'shutdown':
            await trip.workspace.dispose();
            closed = true;
        }
        expect(owner.active, isNull);
        expect(store.writes, 1);
        final written = (await store.project(trip.group))
            .settlements
            .values
            .single;
        expect(
          await trip.workspace.privateReference(trip.group, written.op.opId),
          reference,
        );
      },
    );
  }

  testWidgets('an ambiguous repayment shows checking then retry without undo', (
    tester,
  ) async {
    _viewport(tester, const Size(390, 844));
    final (store, trip) = (await tester.runAsync(() async {
      final store = _LostRepaymentResult();
      final trip = _Trip(ledger: store);
      await trip.create();
      await trip.expense('Train', 7950, _fiat, shares: [2]);
      return (store, trip);
    }))!;
    final release = Completer<void>();
    try {
      await _mount(tester, trip);
      await _tap(tester, find.text('Soldes'));
      final cubit = SettlementCubit(trip.workspace, trip.group);
      addTearDown(cubit.close);
      final owner = trip.workspace.pendingRepayment;
      expect(
        await _drive(tester, () async {
          final projection = await trip.workspace.project(trip.group);
          final transfer = trip.workspace.transfers(projection, _fiat).single;
          return cubit.record(transfer, BigInt.from(1200), null, pending: true);
        }()),
        isTrue,
      );
      store.reconciliationRead = () async {
        await release.future;
        throw StateError('Journal not readable');
      };
      late Future<bool> writing;
      await tester.runAsync(() async {
        writing = owner.flush();
      });
      final banner = find.byType(KitPendingRepaymentBanner);
      await _awaitWidget(
        tester,
        find.textContaining('Vérification du journal…'),
      );
      expect(tester.widget<KitPendingRepaymentBanner>(banner).undo, isNull);
      expect(tester.widget<KitPendingRepaymentBanner>(banner).action, isNull);
      await _capture('repayment-checking');
      release.complete();
      expect(await _drive(tester, writing), isFalse);
      expect(find.textContaining('Écriture non confirmée.'), findsWidgets);
      expect(tester.widget<KitPendingRepaymentBanner>(banner).undo, isNull);
      await _capture('repayment-uncertain');
      store.reconciliationRead = null;
      await _tap(tester, find.text('Revérifier'));
      await _awaitWidget(tester, find.text('Remboursement enregistré'));
      expect(store.writes, 1);
    } finally {
      if (!release.isCompleted) release.complete();
      store.reconciliationRead = null;
      await _tearDownTrip(tester, trip);
    }
  });

  test(
    'a lost web snapshot result never leaves a persisted repayment undoable',
    () async {
      String? durable;
      var loseCompletion = false;
      final store = MemoryLedgerStore(
        readPersisted: () async => durable,
        persist: (snapshot) async {
          durable = snapshot;
          if (loseCompletion) {
            throw StateError('Snapshot result lost after commit');
          }
        },
      );
      final trip = _Trip(ledger: store);
      addTearDown(trip.close);
      await trip.create();
      await trip.expense('Train', 7950, _fiat, shares: [2]);
      final workspace = trip.workspace;
      final projection = await workspace.project(trip.group);
      final cubit = SettlementCubit(workspace, trip.group);
      addTearDown(cubit.close);
      expect(
        await cubit.record(
          workspace.transfers(projection, _fiat).single,
          BigInt.from(1200),
          KitEvidenceInput(
            kind: KitEvidenceKind.onChainReference,
            text: 'ab' * 32,
          ),
          pending: true,
        ),
        isTrue,
      );
      final owner = workspace.pendingRepayment;
      final draft = owner.active!;
      loseCompletion = true;
      final wrote = await owner.flush();
      final reopened = MemoryLedgerStore.restore(
        durable!,
        trustedPreverified: true,
      );
      addTearDown(reopened.close);
      final posted = (await reopened.project(trip.group))
          .settlements
          .values
          .single;
      expect(
        owner.undo(draft),
        isFalse,
        reason: 'The durable ledger contains this repayment',
      );
      expect(wrote, isTrue);
      expect(owner.active, isNull);
      expect((await workspace.project(trip.group)).settlements.keys, [
        posted.op.opId,
      ]);
      expect(
        await workspace.privateReference(trip.group, posted.op.opId),
        'ab' * 32,
      );
    },
  );

  for (final cachedAmount in [false, true]) {
    testWidgets(
      'failed repayment survives remount and cross-group review preserves a dirty expense (cached amount: $cachedAmount)',
      (tester) async {
        _viewport(tester, const Size(390, 844));
        var fail = false;
        final trip = (await tester.runAsync(() async {
          final trip = _Trip(
            ledger: MemoryLedgerStore(
              persist: (_) async {
                if (fail) throw StateError('Write unavailable');
              },
            ),
          );
          await trip.create();
          await trip.expense('Train', 7950, _fiat, shares: [2]);
          await trip.workspace.create(
            title: 'Autre séjour',
            members: [(name: 'Camille', weight: 1), (name: 'Sam', weight: 1)],
            currency: Currency.eur,
            policy: AccountingPolicy.twoPocketFiatPreserved,
          );
          return trip;
        }))!;
        try {
          await _mount(tester, trip);
          await _tap(tester, find.bySemanticsLabel('Ajouter une dépense'));
          final cubit = SettlementCubit(trip.workspace, trip.group);
          addTearDown(cubit.close);
          final staged = await _drive(tester, () async {
            final projection = await trip.workspace.project(trip.group);
            return cubit.record(
              trip.workspace.transfers(projection, _fiat).single,
              BigInt.from(2000),
              null,
              pending: true,
            );
          }());
          expect(staged, isTrue);
          fail = true;
          expect(
            await _drive(tester, trip.workspace.pendingRepayment.flush()),
            isFalse,
          );
          void expectFailure() {
            final banner = tester.widget<KitPendingRepaymentBanner>(
              find.byType(KitPendingRepaymentBanner),
            );
            expect(banner.status, 'Impossible d’enregistrer le règlement.');
            expect(banner.maximum, isNull);
            expect(banner.remaining, isNull);
            expect(
              find.text('Vérifier le remboursement').hitTestable(),
              findsOneWidget,
            );
            expect(find.textContaining('Aperçu · remboursement'), findsNothing);
          }

          expectFailure();
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expectFailure();
          await _tap(tester, find.text('Séjour Lisbonne').first);
          await _tap(tester, find.text('Autre séjour'));
          await _awaitWidget(tester, find.text('Autre séjour'));
          expectFailure();
          await tester.pumpWidget(const SizedBox.shrink());
          await _mount(tester, trip);
          expectFailure();
          await _tap(tester, find.text('Séjour Lisbonne').first);
          await _tap(tester, find.text('Autre séjour'));
          await _awaitWidget(tester, find.text('Autre séjour'));
          await _tap(tester, find.bySemanticsLabel('Ajouter une dépense'));
          final title = find.byType(EditableText).first;
          final entry = find.byType(KitKineticKeypadSheet);
          if (cachedAmount) {
            tester.widget<KitKineticKeypadSheet>(entry).onPocket!();
            await tester.pumpAndSettle();
            tester.widget<KitKineticKeypadSheet>(entry).onDigitsChanged('42');
            await tester.pumpAndSettle();
            tester.widget<KitKineticKeypadSheet>(entry).onPocket!();
            await tester.pumpAndSettle();
          } else {
            await tester.enterText(title, 'Train non enregistré');
          }
          await tester.tap(
            find.text('Vérifier le remboursement').hitTestable(),
          );
          await _awaitWidget(
            tester,
            find
                .text('Termine ou ferme la dépense avant de changer de groupe.')
                .hitTestable(),
          );
          if (cachedAmount) {
            tester.widget<KitKineticKeypadSheet>(entry).onPocket!();
            await tester.pumpAndSettle();
            expect(
              tester.widget<KitKineticKeypadSheet>(entry).amount.raw,
              '42',
            );
          } else {
            expect(
              tester.widget<EditableText>(title).controller.text,
              'Train non enregistré',
            );
          }
          expect(find.byType(KitSettlementRecordSheet), findsNothing);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(find.text('Autre séjour'), findsWidgets);
          await _tap(tester, find.bySemanticsLabel('Ajouter une dépense'));
          await tester.tap(
            find.text('Vérifier le remboursement').hitTestable(),
          );
          await _awaitWidget(tester, find.byType(KitSettlementRecordSheet));
          expect(
            find.byType(KitKineticKeypadSheet, skipOffstage: false),
            findsNothing,
          );
          expect(find.textContaining('de Nadia'), findsWidgets);
          expect(find.textContaining('de Sam'), findsNothing);
          final draft = trip.workspace.pendingRepayment.active!;
          expect(draft.group, trip.group);
          expect(
            draft.actor,
            await _drive(tester, trip.workspace.currentMember(trip.group)),
          );
        } finally {
          await _tearDownTrip(tester, trip);
        }
      },
    );
  }

  for (final pocket in [_fiat, Pocket.sats]) {
    final bitcoin = pocket == Pocket.sats;
    final tag = bitcoin ? 'sats' : 'eur';
    testWidgets(
      '$tag reminder follows the linked pending repayment once and clears copied feedback',
      (tester) async {
        _viewport(tester, const Size(390, 844));
        final io = _ReminderIo();
        final trip = (await tester.runAsync(() async {
          final trip = _Trip();
          await trip.create();
          await trip.expense('Train', 7950, pocket, shares: [2]);
          return trip;
        }))!;
        try {
          final previewLabel = find.text(
            'Aperçu · remboursement en cours d’enregistrement',
          );
          void expectBalance(int minor, {required bool preview}) {
            final hero = tester.widget<KitPersonalBalance>(
              find.byType(KitPersonalBalance),
            );
            final row = tester.widget<KitAmountRow>(
              find.widgetWithText(KitAmountRow, 'Nadia te doit'),
            );
            expect(hero.balance!.exactUnits, BigInt.from(minor));
            expect(row.amount.exactUnits, BigInt.from(minor));
            expect(previewLabel, preview ? findsOneWidget : findsNothing);
          }

          await _mount(tester, trip, io: io);
          await _tap(tester, find.text('Soldes'));
          if (bitcoin) await _tap(tester, find.text('Bitcoin').first);
          await _tap(tester, find.text('Nadia te doit'));
          await _tap(tester, find.text('Détails / Bitcoin'));
          final form = find.byType(KitSettlementRecordSheet);
          final amountField = find
              .descendant(of: form, matching: find.byType(EditableText))
              .first;
          final entered = bitcoin ? '2000' : '20,00';
          await tester.enterText(amountField, entered);
          await tester.testTextInput.receiveAction(TextInputAction.done);
          await tester.pumpAndSettle();
          final request = find.textContaining(
            RegExp(
              bitcoin
                  ? r'Demander 7\s950\ssats à Nadia'
                  : r'Demander 79,50\s€ à Nadia',
            ),
          );
          await tester.scrollUntilVisible(
            request,
            160,
            scrollable: find
                .descendant(of: form, matching: find.byType(Scrollable))
                .first,
          );
          await tester.tap(request);
          await tester.pump();
          final copy = find.text('Copier le rappel');
          await _awaitWidget(tester, copy);
          expectBalance(7950, preview: false);
          await _capture('settlement-request-$tag');
          await _tap(tester, copy);
          await _awaitWidget(tester, find.text('Rappel copié.'));
          final initial = io.reminders.single;
          expect(
            initial,
            matches(
              bitcoin
                  ? r'^Nadia, tu me dois 7\s950\ssats \(Séjour Lisbonne\)\.$'
                  : r'^Nadia, tu me dois 79,50\s€ \(Séjour Lisbonne\)\.$',
            ),
          );
          final projection = await _drive(
            tester,
            trip.workspace.project(trip.group),
          );
          final id = projection.openSettlementRequests.keys.single;
          final transfer = trip.workspace.transfers(projection, pocket).single;
          final cubit = SettlementCubit(trip.workspace, trip.group);
          addTearDown(cubit.close);
          await _drive(
            tester,
            cubit.record(transfer, BigInt.from(2000), null, pending: true),
          );
          expect(trip.workspace.pendingRepayment.active!.record.requestId, id);
          final updated = find.textContaining(
            RegExp(
              bitcoin
                  ? r'Nadia, tu me dois 5\s950\ssats'
                  : r'Nadia, tu me dois 59,50\s€',
            ),
          );
          await _awaitWidget(tester, updated);
          expect(find.text('Rappel copié.'), findsNothing);
          final activeDraft = trip.workspace.pendingRepayment.active!;
          expect(activeDraft.status, PendingRepaymentStatus.waiting);
          final liveProjection = await _drive(
            tester,
            trip.workspace.project(trip.group),
          );
          expect(
            trip.workspace.repaymentPreviewResult(trip.group, liveProjection),
            isA<RepaymentPreview>(),
          );
          final banner = tester.widget<KitPendingRepaymentBanner>(
            find.byType(KitPendingRepaymentBanner),
          );
          expect(banner.status, 'En attente');
          expect(banner.remaining, isNotNull);
          expect(banner.action, isNull);
          expectBalance(5950, preview: true);
          await _capture('existing-reminder-pending-$tag');
          await _tap(tester, copy);
          await _awaitWidget(tester, find.text('Rappel copié.'));
          final partial = io.reminders.last;
          expect(partial, isNot(initial));
          await _tap(tester, find.text('Partager un rappel'));
          await _awaitWidget(tester, updated);
          expect(io.shared, [partial]);
          {
            expect(
              trip.workspace.pendingRepayment.undo(
                trip.workspace.pendingRepayment.active!,
              ),
              isTrue,
            );
            await _awaitWidget(tester, find.text(initial));
            expect(find.text('Rappel copié.'), findsNothing);
            expectBalance(7950, preview: false);
            expect(find.byType(KitPendingRepaymentBanner), findsNothing);
            expect(
              (await _drive(
                tester,
                trip.workspace.project(trip.group),
              )).settlements,
              isEmpty,
            );
            await _capture('existing-reminder-after-undo-$tag');
            final retry = SettlementCubit(trip.workspace, trip.group);
            addTearDown(retry.close);
            await _drive(
              tester,
              retry.record(transfer, BigInt.from(2000), null, pending: true),
            );
            await _awaitWidget(tester, updated);
            await _tap(tester, copy);
            await _awaitWidget(tester, find.text('Rappel copié.'));
          }
          await _drive(tester, trip.workspace.pendingRepayment.flush());
          await _awaitWidget(tester, updated);
          expect(
            find.text('Rappel copié.'),
            findsOneWidget,
            reason: 'The text did not change at posting',
          );
          final posted = await _drive(
            tester,
            trip.workspace.project(trip.group),
          );
          expect(posted.settlements.values.single.record.requestId, id);
          expect(
            posted.openSettlementRequests[id]!.remainingAmount,
            BigInt.from(5950),
          );
          await _awaitWidget(
            tester,
            find.byWidgetPredicate(
              (widget) =>
                  widget is KitPersonalBalance &&
                  widget.balance?.exactUnits == BigInt.from(5950),
            ),
          );
          expectBalance(5950, preview: false);
          expect(find.byType(KitPendingRepaymentBanner), findsNothing);
          await _capture('existing-reminder-after-commit-$tag');
          await _tap(tester, find.text('Enregistrer un paiement reçu'));
          expect(
            tester.widget<EditableText>(amountField).controller.text,
            entered,
          );
        } finally {
          await _tearDownTrip(tester, trip);
        }
      },
    );
  }

  for (final action in ['Modifier', 'Dupliquer']) {
    testWidgets(
      '$action une dépense à part fixe garde le formulaire utilisable sous le minimum',
      (tester) async {
        _viewport(tester, const Size(390, 844));
        final trip = (await tester.runAsync(() async {
          final trip = _Trip();
          await trip.create();
          final opening = FieldOpening.fresh(
            fieldId: CommitmentFieldId.label,
            value: 'Dépense historique',
          );
          await trip.workspace.append(
            trip.group,
            ExpenseAdded(
              kind: ExpenseKind.expense,
              pocket: _fiat,
              amount: BigInt.from(10000),
              payerId: MemberId('m0'),
              occurredAtUtcMinute: trip.workspace.nowMinute,
              labelCommitmentHex: await CommitmentManager.computeCommitmentHex(
                opening,
              ),
              participants: [
                ExpenseShareSpec(
                  memberId: MemberId('m0'),
                  exactShareOverride: BigInt.from(6000),
                ),
                ExpenseShareSpec(memberId: MemberId('m1')),
              ],
            ),
            openings: {CommitmentFieldId.label: opening},
          );
          return trip;
        }))!;
        try {
          await _mount(tester, trip);
          await _tap(tester, find.text('Dépense historique'));
          await _tap(tester, find.text(action));
          final form = find.byType(KitKineticKeypadSheet);
          await _awaitWidget(tester, form);
          final initial = tester.widget<KitKineticKeypadSheet>(form).amount.raw;
          tester.widget<KitKineticKeypadSheet>(form).onDigitsChanged('10,00');
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final label = action == 'Modifier' ? 'Enregistrer' : 'Ajouter';
          expect(
            find.text('Les parts fixes dépassent le montant de la dépense.'),
            findsOneWidget,
          );
          final submit = find.descendant(
            of: form,
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Semantics &&
                  (widget.properties.label?.startsWith(label) ?? false),
            ),
          );
          expect(tester.widget<Semantics>(submit).properties.enabled, isFalse);
          tester.widget<KitKineticKeypadSheet>(form).onDigitsChanged(initial);
          await tester.pumpAndSettle();
          expect(tester.widget<Semantics>(submit).properties.enabled, isTrue);
          await tester.tap(find.text(label));
          for (
            var frame = 0;
            frame < 100 && form.evaluate().isNotEmpty;
            frame++
          ) {
            await tester.pump(const Duration(milliseconds: 16));
            await tester.runAsync(
              () async => Future<void>.delayed(const Duration(milliseconds: 5)),
            );
          }
          expect(form, findsNothing);
          final posted = await _drive(
            tester,
            trip.workspace.project(trip.group),
          );
          final expense = posted.orderedOps
              .map((op) => op.payload)
              .whereType<ExpenseRevision>()
              .last;
          expect(expense.amount, BigInt.from(10000));
          expect(expense.participants.map((s) => s.exactShareOverride), [
            BigInt.from(6000),
            null,
          ]);
        } finally {
          await _tearDownTrip(tester, trip);
        }
      },
    );
  }

  testWidgets(
    'request actions reject a preview-only amount without blocking another pocket',
    (tester) async {
      _viewport(tester, const Size(390, 844));
      final trip = (await tester.runAsync(() async {
        final trip = _Trip();
        await trip.create();
        await trip.expense('Train', 1000, _fiat, shares: [1]);
        await trip.expense('Bus', 800, _fiat, shares: [2]);
        await trip.expense('Taxi', 900, Pocket.sats, shares: [2]);
        final before = await trip.workspace.project(trip.group);
        final transfer = trip.workspace
            .transfers(before, _fiat)
            .firstWhere((t) => t.debtorId == MemberId('m1'));
        final cubit = SettlementCubit(trip.workspace, trip.group)
          ..setOverpaymentConfirmed(true);
        try {
          expect(
            await cubit.record(
              transfer,
              BigInt.from(1300),
              null,
              pending: true,
            ),
            isTrue,
          );
        } finally {
          await cubit.close();
        }
        return trip;
      }))!;
      try {
        await _mount(tester, trip);
        await _tap(tester, find.text('Soldes'));
        final row = find.widgetWithText(KitAmountRow, 'Nadia te doit');
        expect(
          tester.widget<KitAmountRow>(row).amount.exactUnits,
          BigInt.from(500),
        );
        await _tap(tester, row);
        final card = find.byType(KitSettlementActionCard);
        expect(tester.widget<KitSettlementActionCard>(card).onRequest, isNull);
        expect(
          tester.widget<KitSettlementActionCard>(card).requestBlocked,
          isNotNull,
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await _tap(tester, find.text('Bitcoin').first);
        await _tap(tester, row);
        expect(
          tester.widget<KitSettlementActionCard>(card).onRequest,
          isNotNull,
        );
      } finally {
        await _tearDownTrip(tester, trip);
      }
    },
  );

  testWidgets(
    'same-pair request is disabled while pending and enabled for the posted remainder',
    (tester) async {
      _viewport(tester, const Size(390, 844));
      final trip = (await tester.runAsync(() async {
        final trip = _Trip();
        await trip.create();
        await trip.expense('Train', 7950, _fiat, shares: [2]);
        return trip;
      }))!;
      try {
        await _mount(tester, trip);
        await _tap(tester, find.text('Soldes'));
        final projection = await _drive(
          tester,
          trip.workspace.project(trip.group),
        );
        final cubit = SettlementCubit(trip.workspace, trip.group);
        addTearDown(cubit.close);
        await _drive(
          tester,
          cubit.record(
            trip.workspace.transfers(projection, _fiat).single,
            BigInt.from(2000),
            null,
            pending: true,
          ),
        );
        await _tap(tester, find.text('Nadia te doit'));
        await _tap(tester, find.text('Détails / Bitcoin'));
        final request = find.widgetWithText(
          KitTextControl,
          'Demander 59,50\u00a0€ à Nadia',
        );
        final scrollable = find
            .descendant(
              of: find.byType(KitSettlementRecordSheet),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(request, 120, scrollable: scrollable);
        expect(tester.widget<KitTextControl>(request).onTap, isNull);
        await _capture('request-blocked-while-pending-oled');
        await _drive(tester, trip.workspace.pendingRepayment.flush());
        await _awaitWidget(tester, request);
        expect(tester.widget<KitTextControl>(request).onTap, isNotNull);
        await _capture('request-enabled-after-posting-oled');
        await tester.tap(request);
        await tester.pump();
        await _awaitWidget(
          tester,
          find.text('Demande de 59,50\u00a0€ à Nadia'),
        );
        expect(
          (await _drive(
            tester,
            trip.workspace.project(trip.group),
          )).openSettlementRequests.values.single.remainingAmount,
          BigInt.from(5950),
        );
      } finally {
        await _tearDownTrip(tester, trip);
      }
    },
  );

  for (final debtChanged in [false, true]) {
    testWidgets(
      'request blocker describes ${debtChanged ? 'a change to review' : 'a failed write'}',
      (tester) async {
        _viewport(tester, const Size(390, 844));
        var failWrite = false;
        final trip = (await tester.runAsync(() async {
          final trip = _Trip(
            ledger: MemoryLedgerStore(
              persist: (_) async {
                if (failWrite) throw StateError('Fixture: write failed');
              },
            ),
          );
          await trip.create();
          await trip.expense('Train', 7950, _fiat, shares: [2]);
          final projection = await trip.workspace.project(trip.group);
          final cubit = SettlementCubit(trip.workspace, trip.group);
          try {
            final transfer = trip.workspace.transfers(projection, _fiat).single;
            expect(
              await cubit.record(
                transfer,
                BigInt.from(2000),
                null,
                pending: true,
              ),
              isTrue,
            );
            if (debtChanged) {
              await trip.expense('Bus', 500, _fiat, shares: [2]);
            } else {
              failWrite = true;
            }
            expect(await trip.workspace.pendingRepayment.flush(), isFalse);
          } finally {
            await cubit.close();
          }
          return trip;
        }))!;
        try {
          await _mount(tester, trip);
          await _tap(tester, find.text('Soldes'));
          await _tap(tester, find.text('Nadia te doit'));
          final card = tester.widget<KitSettlementActionCard>(
            find.byType(KitSettlementActionCard),
          );
          expect(card.onRequest, isNull);
          expect(
            card.requestBlocked,
            startsWith(
              debtChanged
                  ? 'Le règlement a changé'
                  : 'Impossible d’enregistrer le règlement.',
            ),
          );
        } finally {
          await _tearDownTrip(tester, trip);
        }
      },
    );
  }

  testWidgets(
    'undoing a prior repayment preserves the amount and resets numeric consent',
    (tester) async {
      _viewport(tester, const Size(320, 640));
      final trip = (await tester.runAsync(() async {
        final trip = _Trip();
        await trip.create();
        await trip.expense('Train', 7950, _fiat, shares: [2]);
        return trip;
      }))!;
      try {
        await _mount(tester, trip, scale: 2);
        await _tap(tester, find.text('Soldes'));
        final transfer = trip.workspace
            .transfers(
              await _drive(tester, trip.workspace.project(trip.group)),
              _fiat,
            )
            .single;
        final cubit = SettlementCubit(trip.workspace, trip.group);
        addTearDown(cubit.close);
        await _drive(
          tester,
          cubit.record(transfer, BigInt.from(2200), null, pending: true),
        );
        final previous = trip.workspace.pendingRepayment.active!;
        final row = find.text('Nadia te doit');
        await tester.ensureVisible(row);
        await tester.pumpAndSettle();
        await _tap(tester, row);
        await _tap(tester, find.text('Détails / Bitcoin'));
        final scrollable = find
            .descendant(
              of: find.byType(KitSettlementRecordSheet),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('kit-repayment-amount')),
          90,
          scrollable: scrollable,
        );
        final input = find
            .descendant(
              of: find.byType(KitSettlementRecordSheet),
              matching: find.byType(EditableText),
            )
            .first;
        final controller = tester.widget<EditableText>(input).controller;
        await tester.enterText(input, '70,00');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        final excess = find.textContaining(
          RegExp(r'Confirmer 12,50\s€ de trop'),
        );
        await tester.scrollUntilVisible(excess, 140, scrollable: scrollable);
        await tester.pumpAndSettle();
        await _tap(tester, excess);
        expect(trip.workspace.pendingRepayment.undo(previous), isTrue);
        final revised = find.textContaining(
          RegExp(r'Confirmer la dette actualisée de 79,50\s€'),
        );
        await _awaitWidget(tester, revised);
        expect(controller.text, '70,00');
        final submit = find.widgetWithText(
          KitTextControl,
          'Enregistrer le remboursement',
        );
        expect(tester.widget<KitTextControl>(submit).onTap, isNull);
        await tester.ensureVisible(revised);
        await tester.pumpAndSettle();
        await _tap(tester, revised);
        expect(tester.widget<KitTextControl>(submit).onTap, isNotNull);
        expect(tester.takeException(), isNull);
        await _capture('repayment-updated-320-oled');
      } finally {
        await _tearDownTrip(tester, trip);
      }
    },
  );

  testWidgets(
    'recording an overpayment recomputes the balances and adds only a written history row',
    (tester) async {
      _viewport(tester, const Size(390, 844));
      final trip = (await tester.runAsync(() async {
        final trip = _Trip();
        await trip.create();
        for (final (member, amount) in [(1, 7300), (2, 7950), (3, 7950)]) {
          await trip.expense('Voyage $member', amount, _fiat, shares: [member]);
        }
        for (final member in [1, 2]) {
          final earlier = await trip.workspace.append(
            trip.group,
            SettlementRecorded(
              settlementId: '$member' * 32,
              payerId: MemberId('m$member'),
              payeeId: MemberId('m0'),
              pocket: _fiat,
              amountDischarged: BigInt.from(1200),
            ),
          );
          await trip.workspace.append(
            trip.group,
            SettlementWithdrawn(settlementOpId: earlier.opId),
          );
        }
        return trip;
      }))!;
      try {
        await _mount(tester, trip);
        await _tap(tester, find.text('Soldes'));
        final cubit = SettlementCubit(trip.workspace, trip.group)
          ..setOverpaymentConfirmed(true);
        addTearDown(cubit.close);
        final prepared = await _drive(tester, () async {
          final projection = await trip.workspace.project(trip.group);
          final transfer = trip.workspace
              .transfers(projection, _fiat)
              .singleWhere((t) => t.debtorId == MemberId('m2'));
          return cubit.record(transfer, BigInt.from(9500), null, pending: true);
        }());
        expect(prepared, isTrue);
        expect(find.text('Voir l’historique (3)'), findsNothing);
        expect(
          await _drive(tester, trip.workspace.pendingRepayment.flush()),
          isTrue,
        );
        await _awaitWidget(tester, find.text('Remboursement enregistré'));
        final actual = await _drive(tester, trip.workspace.project(trip.group));
        expect(actual.settlements, hasLength(3));
        expect(
          actual.netBalancesByPocket[_fiat]![MemberId('m0')],
          BigInt.from(13700),
        );
        expect(
          actual.netBalancesByPocket[_fiat]![MemberId('m2')],
          BigInt.from(1550),
        );
        expect(find.text('Réception à confirmer'), findsNothing);
        expect(find.text('Nadia → Toi'), findsNothing);
        final history = find.text('Voir l’historique (3)');
        await tester.scrollUntilVisible(
          history,
          90,
          scrollable: find
              .descendant(
                of: _section(KitTab.balances),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await _capture('balances-recomputed-after-payment');
        await tester.pump(const Duration(seconds: 6));
        await tester.pumpAndSettle();
        expect(history.hitTestable(), findsOneWidget);
        await _capture('balances-recomputed-history-visible');
      } finally {
        await _tearDownTrip(tester, trip);
      }
    },
  );

  for (final (incoming, proof) in [
    (true, true),
    (true, false),
    (false, true),
    (false, false),
  ]) {
    final name =
        'dispute-${incoming ? 'incoming' : 'own'}-${proof ? 'proof' : 'no-proof'}';
    testWidgets(
      '$name uses signed history and keeps the correct lifecycle actions',
      (tester) async {
        _viewport(tester, const Size(390, 844));
        final (trip, peer) = (await tester.runAsync(() async {
          final trip = _Trip();
          await trip.create();
          final group = trip.group;
          final peer = _Trip();
          peer.group = await peer.workspace.join(
            (await trip.workspace.inviteLink(group)).fragment,
          );
          final nadia = MemberId('m2');
          final camille = MemberId('m0');
          await peer.workspace.claim(group, nadia);
          await trip.workspace.ledger.merge(
            (await peer.workspace.ledger.readOps(group))
                .map((row) => row.entry),
          );
          await trip.expense(
            'Train',
            7950,
            _fiat,
            payer: incoming ? 0 : 2,
            shares: [incoming ? 2 : 0],
          );
          await peer.workspace.ledger.merge(
            (await trip.workspace.ledger.readOps(group))
                .map((row) => row.entry),
          );
          final declarer = incoming ? peer.workspace : trip.workspace;
          final counterparty = incoming ? trip.workspace : peer.workspace;
          if (!incoming && !proof) {
            final previous = await declarer.append(
              group,
              SettlementRecorded(
                settlementId: 'd' * 32,
                payerId: camille,
                payeeId: nadia,
                pocket: _fiat,
                amountDischarged: BigInt.from(700),
              ),
            );
            await counterparty.ledger.merge(
              (await declarer.ledger.readOps(group)).map((row) => row.entry),
            );
            await counterparty.append(
              group,
              SettlementConfirmed(settlementOpId: previous.opId),
            );
            await declarer.ledger.merge(
              (await counterparty.ledger.readOps(group))
                  .map((row) => row.entry),
            );
          }
          final record = await declarer.append(
            group,
            SettlementRecorded(
              settlementId: 'c' * 32,
              payerId: incoming ? nadia : camille,
              payeeId: incoming ? camille : nadia,
              pocket: _fiat,
              amountDischarged: BigInt.from(1200),
              evidence: proof
                  ? WireLightningEvidence(paymentHash: 'ab' * 32)
                  : null,
              paidSats: incoming && proof ? BigInt.from(12000) : null,
              settlementRate: incoming && proof
                  ? demoRate(Currency.eur, trip.workspace.clock(), spot: true)
                  : null,
            ),
          );
          await counterparty.ledger.merge(
            (await declarer.ledger.readOps(group)).map((row) => row.entry),
          );
          await counterparty.append(
            group,
            SettlementContested(
              settlementOpId: record.opId,
              reasonCode: 'disputed',
            ),
          );
          await trip.workspace.ledger.merge(
            (await peer.workspace.ledger.readOps(group))
                .map((row) => row.entry),
          );
          return (trip, peer);
        }))!;
        try {
          await _mount(tester, trip);
          await _tap(tester, find.text('Soldes'));
          final row = find.byWidgetPredicate(
            (widget) =>
                widget is KitAmountRow &&
                widget.title == (incoming ? 'Nadia → Toi' : 'Toi → Nadia') &&
                widget.amount.exactUnits == BigInt.from(1200),
          );
          expect(row, findsOneWidget);
          expect(tester.widget<KitAmountRow>(row).subtitle, 'Contesté');
          await tester.ensureVisible(row);
          await tester.pumpAndSettle();
          expect(row.hitTestable(), findsOneWidget);
          if (incoming && !proof) await _capture('contested-action-row');
          await _tap(tester, row);
          await _awaitWidget(tester, find.text('Détail du remboursement'));
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          final disclosure = find.text(
            'Voir l’historique (${!incoming && !proof ? 2 : 1})',
          );
          await tester.scrollUntilVisible(
            disclosure,
            160,
            scrollable: find
                .descendant(
                  of: _section(KitTab.balances),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
          await _tap(tester, disclosure);
          expect(row, findsNWidgets(2));
          final historicRow = row.last;
          await tester.ensureVisible(historicRow);
          await tester.pumpAndSettle();
          expect(find.textContaining('Contesté ·'), findsOneWidget);
          if (incoming && !proof) await _capture('settlement-contested');
          await _tap(tester, historicRow);
          await _awaitWidget(tester, find.text('Détail du remboursement'));
          expect(find.text('Contesté').hitTestable(), findsOneWidget);
          if (proof) {
            expect(
              find.text(
                incoming
                    ? 'Le remboursement n’est plus compté. Tu peux confirmer avec le justificatif.'
                    : 'Le remboursement n’est plus compté. L’autre partie peut confirmer avec le justificatif.',
              ),
              findsOneWidget,
            );
          }
          expect(
            find.text(proof ? 'Référence non vérifiée' : 'Sans preuve'),
            findsOneWidget,
          );
          expect(
            find.text('Nouvelle déclaration'),
            proof ? findsNothing : findsOneWidget,
          );
          expect(
            find.text('Retirer ma déclaration'),
            incoming ? findsNothing : findsOneWidget,
          );
          expect(
            find.text('Confirmer réception'),
            incoming && proof ? findsOneWidget : findsNothing,
          );
          if (incoming && proof) {
            expect(
              find.byWidgetPredicate(
                (widget) =>
                    widget is KitFormattedAmount &&
                    widget.prefix == 'Payé en bitcoin : ' &&
                    widget.amount.exactUnits == BigInt.from(12000),
              ),
              findsOneWidget,
            );
          }
          await _capture(name);
          if (incoming && !proof) await _capture('history-contest-detail');
          if (incoming && proof) {
            await tester.tap(find.text('Confirmer réception'));
            await _awaitWidget(
              tester,
              find.textContaining('Réception confirmée ·'),
            );
            final journal = await _drive(
              tester,
              trip.workspace.project(trip.group),
            );
            final paid = journal.settlements.values.single;
            expect(paid.isPosted, isTrue);
            final confirmation = journal.orderedOps
                .map((op) => op.payload)
                .whereType<SettlementConfirmed>()
                .single;
            expect(confirmation.acceptedEvidenceOpId, paid.op.opId);
            expect(
              journal.netBalancesByPocket[_fiat]![MemberId('m0')],
              BigInt.from(6750),
            );
            await tester.ensureVisible(historicRow);
            await _tap(tester, historicRow);
            final semantics = tester.ensureSemantics();
            try {
              expect(
                find.bySemanticsLabel(
                  RegExp(
                    r'Nadia.*Toi.*Dette libérée : 12,00 euros.*Payé en bitcoin : 12 000 sats',
                  ),
                ),
                findsOneWidget,
              );
            } finally {
              semantics.dispose();
            }
            expect(
              find.byWidgetPredicate(
                (widget) =>
                    widget is KitFormattedAmount &&
                    widget.prefix == 'Dette libérée : ' &&
                    widget.amount.exactUnits == BigInt.from(1200),
              ),
              findsOneWidget,
            );
          }
          if (!incoming && !proof) {
            await _tap(tester, find.text('Retirer ma déclaration'));
            await _awaitWidget(
              tester,
              find.text('Retirer cette déclaration ?'),
            );
            await _capture('history-withdraw-confirmation');
            expect(
              (await _drive(tester, trip.workspace.project(trip.group)))
                  .settlements
                  .values
                  .singleWhere((item) => item.record.settlementId == 'c' * 32)
                  .contestReasonCode,
              isNotNull,
            );
            await _tap(tester, find.text('Annuler'));
            expect(
              (await _drive(
                tester,
                trip.workspace.project(trip.group),
              )).orderedOps.where((op) => op.payload is SettlementWithdrawn),
              isEmpty,
            );
            await tester.ensureVisible(historicRow);
            await _tap(tester, historicRow);
            await _tap(tester, find.text('Retirer ma déclaration'));
            await tester.tap(find.text('Retirer'));
            await _awaitWidget(tester, find.textContaining('Retiré ·'));
            final after = await _drive(
              tester,
              trip.workspace.project(trip.group),
            );
            final withdrawn = after.settlements.values.singleWhere(
              (item) => item.record.settlementId == 'c' * 32,
            );
            expect(withdrawn.isPosted, isFalse);
            expect(withdrawn.contestReasonCode, isNull);
            expect(
              after.netBalancesByPocket[_fiat]![MemberId('m0')],
              BigInt.from(-7250),
            );
            await _capture('history-confirm-withdraw');
          }
        } finally {
          await _tearDownTrip(tester, trip);
          await tester.runAsync(peer.close);
        }
      },
    );
  }

  for (final (dispose, size) in [
    (false, const Size(390, 844)),
    (true, const Size(390, 844)),
    (false, const Size(1024, 800)),
  ]) {
    testWidgets(
      'mark paid leaves the signed journal unchanged until ${dispose ? 'normal disposal' : 'the window ends'} at ${size.width.toInt()} dp',
      (tester) async {
        _viewport(tester, size);
        final trip = (await tester.runAsync(() async {
          final trip = _Trip();
          await trip.create();
          await trip.expense('Train', 7950, _fiat, shares: [1]);
          return trip;
        }))!;
        try {
          await _mount(tester, trip);
          if (size.width < 840) await _tap(tester, find.text('Soldes'));
          await _tap(tester, find.text('Jules te doit'));
          await _tap(tester, find.text('Marquer comme payé'));
          await _awaitWidget(tester, find.textContaining('· En attente'));
          final waitingBanner = tester.widget<KitPendingRepaymentBanner>(
            find.byType(KitPendingRepaymentBanner),
          );
          expect(waitingBanner.spokenStatus, 'Pas encore compté');
          expect(find.text('Remboursement enregistré'), findsNothing);
          expect(
            (await _drive(
              tester,
              trip.workspace.project(trip.group),
            )).settlements,
            isEmpty,
          );
          if (dispose) {
            final pending = trip.workspace.pendingRepayment.active!;
            await tester.pumpWidget(const SizedBox.shrink());
            expect(pending.status, PendingRepaymentStatus.writing);
            for (
              var i = 0;
              i < 80 && pending.status == PendingRepaymentStatus.writing;
              i++
            ) {
              await tester.pump();
              await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 5)),
              );
            }
            expect(pending.status, PendingRepaymentStatus.posted);
          } else {
            await tester.pump(const Duration(seconds: 8));
            await _awaitWidget(tester, find.text('Remboursement enregistré'));
          }
          expect(
            (await _drive(
              tester,
              trip.workspace.project(trip.group),
            )).settlements,
            hasLength(1),
          );
          if (size.width >= 840) {
            final history = find.text('Voir l’historique (1)');
            await tester.ensureVisible(history);
            await _tap(tester, history);
            final row = find.widgetWithText(KitAmountRow, 'Jules → Toi').last;
            await tester.ensureVisible(row);
            await _tap(tester, row);
            await _awaitWidget(tester, find.text('Détail du remboursement'));
            expect(find.text('Noté').hitTestable(), findsOneWidget);
          }
        } finally {
          await _tearDownTrip(tester, trip);
        }
      },
    );
  }

  for (final theme in KitBrightness.values) {
    testWidgets(
      '${theme.name} mobile split has four modes, validates and preserves exact shares',
      (tester) async {
        _viewport(tester, const Size(390, 844));
        final trip = (await tester.runAsync(() async {
          final trip = _Trip();
          await trip.create(weights: {1: 2});
          await trip.workspace.saveUiPreferences(
            brightness: theme.name,
            bitcoinUnit: 'sats',
          );
          return trip;
        }))!;
        final semantics = tester.ensureSemantics();
        try {
          await _mount(tester, trip);
          await _tap(tester, find.bySemanticsLabel('Ajouter une dépense'));
          for (final digit in ['4', '8', ',', '6', '0']) {
            await _tap(tester, find.text(digit).hitTestable());
          }
          await _tap(tester, find.text('Terminer la saisie'));
          await _tap(tester, find.text('Pour 4'));
          final paste = find.text('Coller une facture Lightning');
          expect(paste, findsOneWidget);
          expect(tester.getTopLeft(paste).dx, closeTo(16, 0.5));
          final all = find.text('Tous');
          expect(tester.getTopLeft(all).dx, closeTo(16, 0.5));
          final allTarget = tester.getSize(
            find.widgetWithText(KitTextControl, 'Tous'),
          );
          expect(allTarget.width, greaterThanOrEqualTo(48));
          expect(allTarget.height, greaterThanOrEqualTo(48));
          final tab = find.text('Parts');
          expect(
            tester.widget<Text>(tab).style?.color,
            KitTheme.colorsOf(tester.element(tab)).secondary,
          );
          expect(
            find.widgetWithText(KitSheetHeader, 'Répartition'),
            findsOneWidget,
          );
          expect(find.text('Toi'), findsOneWidget);
          await _tap(tester, find.text('Théo'));
          expect(find.text('3 sur 4 personnes'), findsOneWidget);
          await _capture('split-equal-${theme.name}');
          await _tap(tester, find.text('Théo'));
          await _tap(tester, find.text('Parts'));
          final jules = find.byKey(const ValueKey('kit-split-row-m1'));
          Finder stepper(String label) => find.descendant(
            of: jules,
            matching: find.bySemanticsLabel(label),
          );
          expect(
            find.descendant(of: jules, matching: find.text('2×')),
            findsOneWidget,
          );
          await _tap(
            tester,
            find.descendant(of: jules, matching: find.text('Jules')),
          );
          await _tap(
            tester,
            find.descendant(of: jules, matching: find.text('Jules')),
          );
          expect(
            find.descendant(of: jules, matching: find.text('2×')),
            findsOneWidget,
          );
          await _tap(tester, stepper('Ajouter une part à Jules'));
          expect(
            find.descendant(of: jules, matching: find.text('3×')),
            findsOneWidget,
          );
          await _tap(tester, find.text('%'));
          expect(find.text('Tout est réparti'), findsOneWidget);
          await _capture('split-percent-${theme.name}');
          final apply = find.widgetWithText(KitTextControl, 'Appliquer');
          await tester.enterText(find.byType(EditableText).first, '0');
          await tester.testTextInput.receiveAction(TextInputAction.done);
          await tester.pumpAndSettle();
          expect(find.textContaining(RegExp(r'25\s%')), findsOneWidget);
          expect(tester.widget<KitTextControl>(apply).onTap, isNull);
          await _tap(tester, find.text('Répartir le reste'));
          expect(tester.widget<KitTextControl>(apply).onTap, isNotNull);
          await _tap(tester, find.text('Montants'));
          expect(tester.widget<KitTextControl>(apply).onTap, isNull);
          _expectDisabledPrimary(tester, 'Appliquer');
          expect(
            find.text('Les montants doivent couvrir exactement la dépense.'),
            findsOneWidget,
          );
          await _capture('split-exact-invalid-${theme.name}');
          await _tap(tester, find.text('Répartir le reste'));
          expect(find.text('Tout est réparti'), findsOneWidget);
          expect(tester.widget<KitTextControl>(apply).onTap, isNotNull);
          await _capture('split-exact-valid-${theme.name}');
          await _tap(tester, apply);
          await _tap(tester, find.text('Pour 4'));
          await tester.enterText(find.byType(EditableText).first, '49,00');
          await tester.testTextInput.receiveAction(TextInputAction.done);
          await tester.pumpAndSettle();
          expect(tester.widget<KitTextControl>(apply).onTap, isNull);
          await _tap(tester, find.bySemanticsLabel('Retour'));
          await tester.tap(find.text('Ajouter').hitTestable().last);
          await _awaitWidget(tester, find.text('Dépense ajoutée'));
          final saved = (await _drive(
            tester,
            trip.workspace.project(trip.group),
          )).expenses.single;
          expect(saved.expense.amount, BigInt.from(4860));
          expect(
            saved.expense.participants.map((part) => part.exactShareOverride),
            everyElement(BigInt.from(1215)),
          );
        } finally {
          semantics.dispose();
          await _tearDownTrip(tester, trip);
        }
      },
    );
  }

  testWidgets(
    'mobile split scrolls and keeps Apply reachable at 320 dp and 2x',
    (tester) async {
      _viewport(tester, const Size(320, 640));
      final trip = (await tester.runAsync(() async {
        final trip = _Trip();
        await trip.create();
        return trip;
      }))!;
      try {
        await _mount(tester, trip, scale: 2);
        await _tap(tester, find.bySemanticsLabel('Ajouter une dépense'));
        await _tap(tester, find.text('4').hitTestable());
        await _tap(tester, find.text('Terminer la saisie').hitTestable());
        final split = find.text('Pour 4');
        await tester.ensureVisible(split);
        await tester.pumpAndSettle();
        await _tap(tester, split);
        final exact = find.text('Montants');
        await tester.ensureVisible(exact);
        await tester.pumpAndSettle();
        await _tap(tester, exact);
        final apply = find.widgetWithText(KitTextControl, 'Appliquer');
        expect(apply.hitTestable(), findsOneWidget);
        expect(tester.widget<KitTextControl>(apply).onTap, isNull);
        expect(find.byType(RawScrollbar), findsWidgets);
        final distribute = find.text('Répartir le reste');
        await tester.scrollUntilVisible(
          distribute,
          150,
          scrollable: find
              .descendant(
                of: find.byType(RawScrollbar).last,
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await _tap(tester, distribute);
        expect(tester.widget<KitTextControl>(apply).onTap, isNotNull);
        expect(apply.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        await _tearDownTrip(tester, trip);
      }
    },
  );

  for (final (locale, paid, received, empty, withdrawn) in [
    (
      'ru',
      'Оплачено мной',
      'Получено мной',
      'Нечего погашать',
      'Расчёт отозван',
    ),
    (
      'uk',
      'Сплачено мною',
      'Отримано мною',
      'Немає чого погашати',
      'Розрахунок відкликано',
    ),
  ]) {
    testWidgets(
      '$locale settlement wording fits actual screens at 320 dp and 2x',
      (tester) async {
        _viewport(tester, const Size(320, 640));
        final names = KitStrings.ofLocale(locale);
        final t = await BagatelleLocalizations.delegate.load(Locale(locale));
        final trip = (await tester.runAsync(() async {
          final trip = _Trip();
          await trip.create();
          return trip;
        }))!;
        try {
          await _mount(tester, trip, locale: locale, scale: 2);
          await _tap(tester, find.text(names.balancesTab));
          expect(find.text(empty), findsOneWidget);
          for (final viewerPays in [false, true]) {
            await tester.pumpWidget(const SizedBox.shrink());
            await _drive(
              tester,
              trip.expense(
                'Train',
                viewerPays ? 2400 : 1200,
                _fiat,
                payer: viewerPays ? 1 : 0,
                shares: viewerPays ? [0] : [1],
              ),
            );
            if (viewerPays) {
              await _drive(tester, () async {
                final op = await trip.workspace.append(
                  trip.group,
                  SettlementRecorded(
                    settlementId: 'b' * 32,
                    payerId: MemberId('m0'),
                    payeeId: MemberId('m1'),
                    pocket: _fiat,
                    amountDischarged: BigInt.one,
                  ),
                );
                await trip.workspace.append(
                  trip.group,
                  SettlementWithdrawn(settlementOpId: op.opId),
                );
              }());
            }
            await _mount(tester, trip, locale: locale, scale: 2);
            await _tap(tester, find.text(names.balancesTab));
            final transfer = find.text(
              viewerPays ? t.oweToMember('Jules') : t.memberOwesYou('Jules'),
            );
            await tester.ensureVisible(transfer);
            await tester.pumpAndSettle();
            await _tap(tester, transfer);
            await _tap(tester, find.text(t.settlementDetailsBitcoin));
            await _awaitWidget(tester, find.byType(KitSettlementRecordSheet));
            final label = viewerPays ? paid : received;
            expect(find.textContaining('$label:'), findsOneWidget);
            expect(
              find.widgetWithText(KitSheetHeader, t.repaymentTitle),
              findsOneWidget,
            );
            expect(
              find
                  .widgetWithText(KitTextControl, t.repaymentRecordAction)
                  .hitTestable(),
              findsOneWidget,
            );
            expect(tester.takeException(), isNull);
          }
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          final history = find.text(t.showSettlementHistory(1));
          await tester.scrollUntilVisible(
            history,
            180,
            scrollable: find
                .descendant(
                  of: _section(KitTab.balances),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
          await tester.pumpAndSettle();
          final disclosure = find.widgetWithText(
            KitDisclosureControl,
            t.showSettlementHistory(1),
          );
          expect(tester.getSize(disclosure).height, greaterThanOrEqualTo(48));
          expect(tester.getTopLeft(history).dx, 16);
          await _tap(tester, history);
          final date = names.formatCalendarDayLabel(13, 6, 2026);
          final row = find.widgetWithText(KitAmountRow, '$withdrawn · $date');
          await Scrollable.ensureVisible(tester.element(row), alignment: 0.5);
          await tester.pumpAndSettle();
          const rowTop = Alignment(0, -0.75);
          expect(row.hitTestable(at: rowTop), findsOneWidget);
          await tester.tapAt(rowTop.withinRect(tester.getRect(row)));
          await _awaitWidget(tester, find.text(t.repaymentHistoryDetail));
          final status = find.text(withdrawn);
          await tester.ensureVisible(status);
          expect(status.hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
        } finally {
          await _tearDownTrip(tester, trip);
        }
      },
    );
  }

  testWidgets('Armenian request feedback fits at 320 dp and 2x', (
    tester,
  ) async {
    _viewport(tester, const Size(320, 640));
    final t = await BagatelleLocalizations.delegate.load(const Locale('hy'));
    final trip = (await tester.runAsync(() async {
      final trip = _Trip();
      await trip.create();
      await trip.expense('Train', 1200, _fiat, shares: [1]);
      return trip;
    }))!;
    try {
      await _mount(tester, trip, locale: 'hy', scale: 2);
      final strings = KitStrings.ofLocale('hy');
      await _tap(tester, find.text(strings.balancesTab));
      final transfer = find.text(t.memberOwesYou('Jules'));
      await tester.ensureVisible(transfer);
      await tester.pumpAndSettle();
      await _tap(tester, transfer);
      await _tap(tester, find.text(strings.request));
      final message = find.text(
        'Հարցումը գրանցված է · հաշվեկշիռները չեն փոխվել։',
      );
      final panel = find.widgetWithText(KitSheetHeader, t.repaymentTitle);
      await _awaitWidget(tester, panel);
      final list = find.byType(ListView).last;
      await tester.scrollUntilVisible(
        message,
        110,
        scrollable: find
            .descendant(of: list, matching: find.byType(Scrollable))
            .first,
      );
      await Scrollable.ensureVisible(tester.element(message), alignment: 0.5);
      await tester.pumpAndSettle();
      expect(message.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      await _tearDownTrip(tester, trip);
    }
  });

  testWidgets(
    'each satoshi amount has one visible marker in feed, balance, entry, detail and settlement',
    (tester) async {
      _viewport(tester, const Size(390, 844));
      final trip = (await tester.runAsync(() async {
        final trip = _Trip();
        await trip.create();
        await trip.workspace.saveUiPreferences(
          brightness: 'oled',
          bitcoinUnit: 'sats',
        );
        await trip.expense('Café du port', 2300, Pocket.sats, shares: [1]);
        return trip;
      }))!;

      void checkVectorAmounts(Finder scope) {
        final target = find.descendant(
          of: scope,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is KitFormattedAmount && widget.amount.pocket.isSats,
          ),
          matchRoot: true,
        );
        expect(target, findsWidgets);
        for (final element in target.evaluate()) {
          final amount = find.byWidget(element.widget);
          expect(
            find.descendant(of: amount, matching: find.byType(KitSatoshiGlyph)),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: amount,
              matching: find.textContaining(
                RegExp(r'\bsats\b'),
                findRichText: true,
              ),
            ),
            findsNothing,
          );
        }
      }

      try {
        await _mount(tester, trip);
        final row = find.byType(KitOtherPocketRow);
        expect(
          find.descendant(
            of: row,
            matching: find.textContaining(
              RegExp(r'2\s300\ssats'),
              findRichText: true,
            ),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: row, matching: find.byType(KitSatoshiGlyph)),
          findsNothing,
        );
        await _tap(tester, row);
        checkVectorAmounts(_section(KitTab.expenses));
        await _tap(tester, find.text('Café du port'));
        checkVectorAmounts(
          find
              .ancestor(
                of: find.text('Détail de la dépense'),
                matching: find.byType(SizedBox),
              )
              .first,
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await _tap(tester, find.text('Soldes'));
        checkVectorAmounts(find.byType(KitPersonalBalance));
        await _tap(tester, find.text('Jules te doit'));
        checkVectorAmounts(find.byType(KitSettlementActionCard));
        await _tap(tester, find.text('Détails / Bitcoin'));
        final record = find.byType(KitSettlementRecordSheet);
        expect(
          find.descendant(
            of: record,
            matching: find.textContaining(
              RegExp(r'J’ai reçu 2\s300\ssats de Jules'),
            ),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: record,
            matching: find.textContaining(
              RegExp(r'Demander 2\s300\ssats à Jules'),
            ),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: record, matching: find.byType(KitSatoshiGlyph)),
          findsNothing,
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await _tap(tester, find.bySemanticsLabel('Ajouter une dépense'));
        await _tap(tester, find.text('2').hitTestable());
        checkVectorAmounts(find.byType(KitKineticKeypadSheet));
      } finally {
        await _tearDownTrip(tester, trip);
      }
    },
  );

  test('debt and settlement labels use consistent familiar wording and named roles', () async {
    for (final (locale, youOwe, creditor, payer, receipt) in [
      (
        'ru',
        'Твой долг',
        'Твой долг · кредитор: Sam',
        'Плательщик: Sam',
        'Получение платежа подтверждено',
      ),
      (
        'uk',
        'Твій борг',
        'Твій борг · кредитор: Sam',
        'Платник: Sam',
        'Отримання платежу підтверджено',
      ),
      (
        'hy',
        'Դու պարտք ունես',
        'Քո պարտքը · պարտատեր՝ Sam',
        'Վճարող՝ Sam',
        'Ստացումը հաստատված է',
      ),
    ]) {
      final group = await BagatelleLocalizations.delegate.load(Locale(locale));
      final kit = KitStrings.ofLocale(locale);
      expect(group.youOwe, youOwe);
      expect(group.oweToMember('Sam'), creditor);
      expect(kit.paidBy('Sam'), payer);
      expect(group.receiptConfirmed, receipt);
      expect(
        group.repaymentBetween('Sam', 'Nadia', '20'),
        allOf(
          contains('Sam'),
          contains('Nadia'),
          contains('20'),
          isNot(contains('→')),
        ),
      );
    }
    final spanish = await BagatelleLocalizations.delegate.load(
      const Locale('es'),
    );
    expect(spanish.atBalance, 'Sin deudas');
    expect(const KitStrings.es().allSettled, 'Sin deudas.');
  });

  if (const bool.fromEnvironment('GROUP_SEARCH_BENCHMARK')) {
    testWidgets('benchmark mobile search over 500 signed expenses', (
      tester,
    ) async {
      _viewport(tester, const Size(390, 844));
      final trip = (await tester.runAsync(() async {
        final trip = _Trip();
        await trip.create();
        for (var i = 0; i < 500; i++) {
          await trip.expense(
            'Receipt ${i.toString().padLeft(3, '0')}',
            100 + i,
            _fiat,
            minutesAgo: i,
          );
        }
        return trip;
      }))!;
      try {
        await _mount(tester, trip);
        await _tap(tester, find.bySemanticsLabel('Rechercher et filtrer'));
        await _tap(tester, find.text('Rechercher'));
        final input = find.byType(EditableText);
        final samples = <int>[];
        for (var i = 0; i < 40; i++) {
          final query = ['', 'receipt 0', 'receipt 19', 'not found'][i % 4];
          final watch = Stopwatch()..start();
          await tester.enterText(input, query);
          await tester.pump();
          watch.stop();
          if (i >= 8) samples.add(watch.elapsedMicroseconds);
          await tester.pumpAndSettle();
        }
        expect(find.text('Aucun résultat'), findsOneWidget);
        samples.sort();
        // ignore: avoid_print
        print(
          'search-500 n=${samples.length} median_us=${samples[16]} p95_us=${samples[30]}',
        );
      } finally {
        await _tearDownTrip(tester, trip);
      }
    }, timeout: const Timeout(Duration(minutes: 5)));
  }

  testWidgets(
    'creditor chooses an equal-amount request before reminding and recording',
    (tester) async {
      _viewport(tester, const Size(390, 844));
      final trip = (await tester.runAsync(() async {
        final trip = _Trip();
        await trip.create();
        await trip.expense('Train', 6000, _fiat, shares: [1]);
        for (final (index, id) in ['a', 'b'].indexed) {
          await trip.workspace.append(
            trip.group,
            SettlementRequested(
              requestId: id * 32,
              creditorId: MemberId('m0'),
              debtorId: MemberId('m1'),
              pocket: _fiat,
              amount: BigInt.from(2000),
            ),
            expenseClock: CoarseHlc(
              CoarseHlc.utcMinute(DateTime.utc(2026, 6, 14 + index, 12)),
              0,
            ),
          );
        }
        return trip;
      }))!;
      try {
        await _mount(tester, trip);
        await _tap(tester, find.text('Soldes'));
        final transfer = find.text('Jules te doit');
        await tester.ensureVisible(transfer);
        await _tap(tester, transfer);
        await _tap(tester, find.text('Copier / partager un rappel'));
        await _awaitWidget(tester, find.text('Quelle demande ?'));
        final choices = find.widgetWithText(KitAmountRow, 'Demande à Jules');
        expect(choices, findsNWidgets(2));
        final rows = tester.widgetList<KitAmountRow>(choices).toList();
        final context = tester.element(choices.first);
        final strings = KitTheme.stringsOf(context);
        final second = strings.formatCalendarDayLabel(15, 6, 2026);
        expect(rows.map((row) => row.subtitle), {
          strings.formatCalendarDayLabel(14, 6, 2026),
          second,
        });
        await _capture('v1-creditor-request-chooser');
        await _tap(
          tester,
          find.byWidget(rows.singleWhere((row) => row.subtitle == second)),
        );
        final record = find.text('Enregistrer un paiement reçu').hitTestable();
        await _awaitWidget(tester, record);
        await _tap(tester, record);
        final form = find.byType(KitSettlementRecordSheet);
        await _awaitWidget(tester, form);
        expect(
          tester.widget<KitSettlementRecordSheet>(form).amount.exactUnits,
          BigInt.from(2000),
        );
        await _tap(tester, find.text('Enregistrer le remboursement'));
        final pending = trip.workspace.pendingRepayment.active!;
        expect(pending.record.requestId, 'b' * 32);
        expect(trip.workspace.pendingRepayment.undo(pending), isTrue);
      } finally {
        await _tearDownTrip(tester, trip);
      }
    },
  );

  testWidgets(
    'multiple incoming requests need an explicit choice before recording',
    (tester) async {
      _viewport(tester, const Size(390, 844));
      final (trip, peer) = (await tester.runAsync(() async {
        final trip = _Trip();
        await trip.create();
        await trip.expense('Train', 6000, _fiat, payer: 1, shares: [0]);
        final peer = _Trip();
        peer.group = await peer.workspace.join(
          (await trip.workspace.inviteLink(trip.group)).fragment,
        );
        await peer.workspace.claim(peer.group, MemberId('m1'));
        await peer.workspace.ledger.merge(
          (await trip.workspace.ledger.readOps(trip.group))
              .map((row) => row.entry),
        );
        for (final (id, amount) in [('a', 2000), ('b', 4000)]) {
          await peer.workspace.append(
            peer.group,
            SettlementRequested(
              requestId: id * 32,
              creditorId: MemberId('m1'),
              debtorId: MemberId('m0'),
              pocket: _fiat,
              amount: BigInt.from(amount),
            ),
          );
        }
        await trip.workspace.ledger.merge(
          (await peer.workspace.ledger.readOps(peer.group))
              .map((row) => row.entry),
        );
        return (trip, peer);
      }))!;
      try {
        await _mount(tester, trip);
        await _tap(tester, find.text('Soldes'));
        final transfer = find.text('Tu dois à Jules');
        await tester.ensureVisible(transfer);
        await _tap(tester, transfer);
        await _tap(tester, find.text('Détails / Bitcoin'));
        await _awaitWidget(tester, find.text('Quelle demande ?'));
        expect(find.byType(KitSettlementRecordSheet), findsNothing);
        await _capture('k5-actual-chooser-oled-1');
        final choice = find
            .descendant(
              of: find.byType(ListView).last,
              matching: find.widgetWithText(KitAmountRow, 'Jules te demande'),
            )
            .evaluate()
            .map((element) => element.widget)
            .whereType<KitAmountRow>()
            .singleWhere((row) => row.amount.exactUnits == BigInt.from(4000));
        await _tap(tester, find.byWidget(choice));
        final form = find.byType(KitSettlementRecordSheet);
        await _awaitWidget(tester, form);
        expect(
          tester.widget<KitSettlementRecordSheet>(form).amount.exactUnits,
          BigInt.from(4000),
        );
        final submit = find.text('Enregistrer le remboursement');
        await _tap(tester, submit);
        final staged = trip.workspace.pendingRepayment.active!;
        expect(staged.record.requestId, 'b' * 32);
        expect(trip.workspace.pendingRepayment.undo(staged), isTrue);
      } finally {
        await _tearDownTrip(tester, trip);
        await _drive(tester, peer.close());
      }
    },
  );

  testWidgets('incoming requests open their own pocket from the feed', (
    tester,
  ) async {
    _viewport(tester, const Size(390, 844));
    final (trip, peer) = (await tester.runAsync(() async {
      final trip = _Trip();
      await trip.create();
      await trip.workspace.saveUiPreferences(
        brightness: 'oled',
        bitcoinUnit: 'sats',
      );
      await trip.expense(
        'Bitcoin expense',
        2300,
        Pocket.sats,
        payer: 1,
        shares: [0],
      );
      final peer = _Trip();
      peer.group = await peer.workspace.join(
        (await trip.workspace.inviteLink(trip.group)).fragment,
      );
      await peer.workspace.claim(peer.group, MemberId('m1'));
      await peer.workspace.ledger.merge(
        (await trip.workspace.ledger.readOps(trip.group))
            .map((row) => row.entry),
      );
      await peer.workspace.append(
        peer.group,
        SettlementRequested(
          requestId: 'a' * 32,
          creditorId: MemberId('m1'),
          debtorId: MemberId('m0'),
          pocket: Pocket.sats,
          amount: BigInt.from(2300),
        ),
      );
      await trip.workspace.ledger.merge(
        (await peer.workspace.ledger.readOps(peer.group))
            .map((row) => row.entry),
      );
      return (trip, peer);
    }))!;
    try {
      await _mount(tester, trip);
      await _tap(tester, find.text('1 demande à consulter'));
      expect(find.textContaining('Jules te demande'), findsOneWidget);
      expect(find.text('Tu dois à Jules'), findsOneWidget);
      final ledger = trip.workspace;
      final recorded = await _drive(tester, () async {
        final current = await ledger.project(trip.group);
        final transfer = ledger.transfers(current, Pocket.sats).single;
        final owner = SettlementCubit(
          ledger,
          trip.group,
          expectation: SettlementExpectation(
            transfer: transfer,
            owed: transfer.amount,
            request: current.openSettlementRequests['a' * 32],
          ),
        );
        try {
          return await owner.record(
            transfer,
            transfer.amount,
            null,
            pending: true,
          );
        } finally {
          await owner.close();
        }
      }());
      expect(recorded, isTrue);
      await tester.pump();
      expect(find.textContaining('Jules te demande'), findsNothing);
      await _tap(tester, find.text('Dépenses'));
      expect(find.text('1 demande à consulter'), findsNothing);
      await _tap(tester, find.text('Annuler l’enregistrement'));
      await _awaitWidget(tester, find.text('1 demande à consulter'));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() async {
        await peer.expense('Euro expense', 1200, _fiat, payer: 1, shares: [0]);
        await peer.workspace.append(
          peer.group,
          SettlementRequested(
            requestId: 'b' * 32,
            creditorId: MemberId('m1'),
            debtorId: MemberId('m0'),
            pocket: _fiat,
            amount: BigInt.from(1200),
          ),
        );
        await trip.workspace.ledger.merge(
          (await peer.workspace.ledger.readOps(peer.group))
              .map((row) => row.entry),
        );
      });
      await _mount(tester, trip);
      await _tap(tester, find.text('2 demandes à consulter'));
      final euroRequest = find.widgetWithText(KitAmountRow, 'Jules te demande');
      expect(
        tester.widget<KitAmountRow>(euroRequest).amount.exactUnits,
        BigInt.from(1200),
      );
      await _tap(tester, find.bySemanticsLabel('Voir les soldes en bitcoin'));
      final bitcoinRequest = find.widgetWithText(
        KitAmountRow,
        'Jules te demande',
      );
      expect(
        tester.widget<KitAmountRow>(bitcoinRequest).amount.exactUnits,
        BigInt.from(2300),
      );
    } finally {
      await _tearDownTrip(tester, trip);
      await tester.runAsync(peer.close);
    }
  });

  for (final (kind, sign, label) in [
    (ExpenseKind.refund, '-', 'Part remboursée'),
    (ExpenseKind.advance, '+', 'Avance à un ami'),
  ]) {
    testWidgets('${kind.name} detail has a signed type-specific amount', (
      tester,
    ) async {
      _viewport(tester, const Size(390, 844));
      final trip = (await tester.runAsync(() async {
        final trip = _Trip();
        await trip.create();
        await trip.expense(
          'Adjustment',
          1000,
          _fiat,
          kind: kind,
          shares: kind == ExpenseKind.advance ? [1] : [0, 1],
        );
        return trip;
      }))!;
      try {
        await _mount(tester, trip);
        await _tap(tester, find.text('Adjustment'));
        final detail = tester.widget<KitAmountRow>(
          find.widgetWithText(KitAmountRow, label),
        );
        expect(
          detail.amount.exactUnits,
          BigInt.from(kind == ExpenseKind.advance ? 1000 : -500),
        );
        expect(detail.amount.sign.isNotEmpty, isTrue, reason: sign);
        expect(find.text('Ta part'), findsNothing);
      } finally {
        await _tearDownTrip(tester, trip);
      }
    });
  }

  testWidgets('no relay is shown in settings, not as an unshared feed banner', (
    tester,
  ) async {
    _viewport(tester, const Size(390, 844));
    final trip = (await tester.runAsync(() async {
      final trip = _Trip(store: _DurableFixtureSecrets());
      await trip.create();
      await trip.expense('Recorded locally', 2400, _fiat);
      return trip;
    }))!;
    try {
      await _mount(tester, trip);
      expect(find.byType(KitDurabilityPill), findsNothing);
      expect(find.textContaining('pas encore partagé'), findsNothing);
      await _tap(tester, find.bySemanticsLabel('Menu'));
      expect(find.widgetWithText(KitSummaryRow, 'Stockage'), findsOneWidget);
      expect(find.widgetWithText(KitSummaryRow, 'Partage'), findsOneWidget);
      expect(find.text('Aucun relais configuré.'), findsOneWidget);
      expect(find.text('Enregistré sur cet appareil'), findsOneWidget);
      expect(find.text('Synchronisé avec les pairs'), findsNothing);
    } finally {
      await _tearDownTrip(tester, trip);
    }
  });

  testWidgets('settings stack long accounting values at 320 dp and 2×', (
    tester,
  ) async {
    _viewport(tester, const Size(320, 844));
    final trip = (await tester.runAsync(() async {
      final trip = _Trip(temporary: true);
      await trip.create();
      return trip;
    }))!;
    try {
      await _mount(tester, trip, scale: 2);
      await _tap(tester, find.bySemanticsLabel('Menu'));
      final heading = find.text('Comptabilité du groupe');
      final value = find.text('Garder EUR et bitcoin séparés');
      await tester.ensureVisible(heading);
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(value).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(heading).dy),
      );
      expect(tester.getTopLeft(value).dx, tester.getTopLeft(heading).dx);
      expect(find.widgetWithText(KitSummaryRow, 'Stockage'), findsOneWidget);
      expect(find.widgetWithText(KitSummaryRow, 'Partage'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _capture('settings-oled-320-2');
    } finally {
      await _tearDownTrip(tester, trip);
    }
  });

  for (final theme in KitBrightness.values) {
    testWidgets(
      '${theme.name} verified local writes disappear from feed and settings after relay acceptance',
      (tester) async {
        debugDefaultTargetPlatformOverride = theme == KitBrightness.paper
            ? TargetPlatform.linux
            : TargetPlatform.android;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        _viewport(tester, const Size(390, 844));
        final syncGate = Completer<PublishResult>();
        final (trip, engine, connection) = (await tester.runAsync(() async {
          final relay = TestRelay('step-7-${theme.name}');
          final connection = relay.connect();
          late GroupSyncEngine engine;
          final trip = _Trip(
            store: _DurableFixtureSecrets(),
            synchronizeGroup: (_, {bool force = false}) => syncGate.future,
          );
          await trip.seedLisbon(theme);
          await trip.workspace.configureRelays(trip.group, [relay.uri]);
          unawaited(trip.workspace.synchronize(trip.group));
          engine = GroupSyncEngine(
            groupId: trip.group,
            groupSecret32: (await trip.workspace.keys.loadGroupSecret(
              trip.group,
            ))!,
            ledger: RepositorySyncLedger(trip.workspace.ledger),
            store: trip.workspace.syncStore,
            secretsStore: trip.secrets,
            relays: [connection],
          );
          return (trip, engine, connection);
        }))!;
        try {
          final pending = theme == KitBrightness.paper
              ? 'Enregistré sur cet appareil, pas encore partagé'
              : 'Enregistré sur ce téléphone, pas encore partagé';
          await _mount(tester, trip);
          await _awaitWidget(tester, find.text(pending));
          await _capture('network-unsent-${theme.name}');
          await _tap(tester, find.bySemanticsLabel('Menu'));
          // The feed under the modal is not the settings status.
          await _awaitWidget(tester, find.text(pending).hitTestable());
          await _capture('network-settings-${theme.name}');
          expect(
            await _drive(tester, engine.publish()),
            PublishResult.advertised,
          );
          await _awaitWidget(
            tester,
            find.text('Aucune écriture en attente').hitTestable(),
          );
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(find.text(pending), findsNothing);
          await _capture('network-shared-${theme.name}');
        } finally {
          syncGate.complete(PublishResult.deferred);
          await tester.runAsync(() async {
            await engine.close();
            connection.close();
          });
          await _tearDownTrip(tester, trip);
        }
      },
    );
  }

  testWidgets('a delayed share result cannot paint the next group', (
    tester,
  ) async {
    _viewport(tester, const Size(390, 844));
    final (secrets, trip) = (await tester.runAsync(() async {
      final secrets = _DelayedRelayRead();
      final trip = _Trip(
        store: secrets,
        synchronizeGroup: (_, {bool force = false}) async =>
            PublishResult.deferred,
      );
      await trip.create();
      await trip.workspace.create(
        title: 'Autre séjour',
        members: [(name: 'Camille', weight: 1), (name: 'Sam', weight: 1)],
        currency: Currency.eur,
        policy: AccountingPolicy.twoPocketFiatPreserved,
      );
      return (secrets, trip);
    }))!;
    try {
      await _mount(tester, trip);
      secrets.group = trip.group;
      await _drive(
        tester,
        trip.workspace.configureRelays(trip.group, [
          Uri.parse('wss://delayed.invalid'),
        ]),
      );
      await _drive(tester, secrets.started.future);
      await _tap(tester, find.text('Séjour Lisbonne').first);
      await _tap(tester, find.text('Autre séjour'));
      await _awaitWidget(tester, find.text('Autre séjour'));
      await _tap(tester, find.bySemanticsLabel('Menu'));
      await _awaitWidget(tester, find.text('Aucun relais configuré.'));
      secrets.release.complete();
      expect(
        await _drive(tester, trip.workspace.shareState(trip.group)),
        GroupShareState.unsharedLocalWrites,
      );
      expect(find.text('Aucun relais configuré.'), findsOneWidget);
      expect(find.textContaining('pas encore partagé'), findsNothing);
    } finally {
      if (!secrets.release.isCompleted) secrets.release.complete();
      await _tearDownTrip(tester, trip);
    }
  });

  for (final temporary in [true, false]) {
    testWidgets(
      'temporary or unknown share state stays in settings ($temporary)',
      (tester) async {
        _viewport(tester, const Size(390, 844));
        final trip = (await tester.runAsync(() async {
          final creator = _Trip(
            store: _DurableFixtureSecrets(),
            temporary: temporary,
          );
          await creator.create();
          if (temporary) return creator;
          final ledger = MemoryLedgerStore.restore(
            (creator.workspace.ledger as MemoryLedgerStore).snapshot(),
          );
          await creator.workspace.dispose();
          await creator.workspace.ledger.close();
          await creator.workspace.syncStore.close();
          final restored = _Trip(
            ledger: ledger,
            store: creator.secrets,
            synchronizeGroup: (_, {bool force = false}) async =>
                PublishResult.deferred,
          )..group = creator.group;
          await restored.workspace.configureRelays(restored.group, [
            Uri.parse('wss://unknown.invalid'),
          ]);
          expect(
            await restored.workspace.shareState(restored.group),
            GroupShareState.unknown,
          );
          return restored;
        }))!;
        try {
          await _mount(tester, trip);
          final text = find.text(
            temporary ? 'Session temporaire.' : 'État du partage inconnu.',
          );
          expect(text, findsNothing);
          expect(find.textContaining('pas encore partagé'), findsNothing);
          await _tap(tester, find.bySemanticsLabel('Menu'));
          await _awaitWidget(tester, text);
        } finally {
          await _tearDownTrip(tester, trip);
        }
      },
    );
  }

  for (final theme in KitBrightness.values) {
    testWidgets(
      '${theme.name} group summaries show genuine activity and let users create with the selected currency',
      (tester) async {
        _viewport(tester, const Size(390, 844));
        final trip = (await tester.runAsync(() async {
          final trip = _Trip();
          await trip.seedLisbon(theme);
          final workspace = trip.workspace;
          Future<GroupId> group(String name) => workspace.create(
            title: name,
            members: [(name: 'Camille', weight: 1), (name: 'Jules', weight: 1)],
            currency: Currency.eur,
            policy: AccountingPolicy.twoPocketFiatPreserved,
          );
          await group('Week-end Annecy');
          final settled = await group('Démo Lyon');
          await workspace.append(
            settled,
            ExpenseAdded(
              pocket: _fiat,
              payerId: MemberId('m0'),
              participants: [ExpenseShareSpec(memberId: MemberId('m0'))],
              occurredAtUtcMinute: workspace.nowMinute,
              amount: BigInt.from(1000),
              kind: ExpenseKind.expense,
            ),
          );
          return trip;
        }))!;
        try {
          await _mount(tester, trip);
          await _tap(tester, find.text('Séjour Lisbonne').first);
          await _awaitWidget(tester, find.text('Quitte').hitTestable());
          Finder summary(String title) =>
              find.widgetWithText(KitSummaryRow, title);
          expect(
            tester.widget<KitSummaryRow>(summary('Week-end Annecy')).value,
            isNull,
          );
          expect(
            tester.widget<KitSummaryRow>(summary('Démo Lyon')).spokenValue,
            'Quitte',
          );
          expect(
            tester.widget<KitSummaryRow>(summary('Séjour Lisbonne')).subtitle,
            '4 participants',
          );
          await _capture(
            theme == KitBrightness.paper ? 'groups-switcher' : 'groups-settled',
          );
          await _tap(tester, find.text('Nouveau groupe'));
          final submit = find.widgetWithText(KitTextControl, 'Créer le groupe');
          expect(tester.widget<KitTextControl>(submit).onTap, isNull);
          expect(
            find.text('Donne un nom à ton groupe.').hitTestable(),
            findsOneWidget,
          );
          final input = find.byType(EditableText);
          await tester.enterText(input.at(0), 'Nouveau séjour');
          await tester.enterText(input.at(1), 'Camille');
          await _tap(tester, find.text('Devise de départ'));
          await _tap(
            tester,
            find.byWidgetPredicate(
              (widget) =>
                  widget is KitTextControl && widget.pocket?.code == 'USD',
            ),
          );
          for (final name in ['Jules', 'Nadia']) {
            await tester.enterText(
              find.byKey(const ValueKey('new-group-member-outline')),
              name,
            );
            await _tap(tester, find.bySemanticsLabel('Ajouter le participant'));
          }
          await tester.testTextInput.receiveAction(TextInputAction.done);
          await tester.pumpAndSettle();
          if (theme == KitBrightness.paper) {
            await _capture('new-group-participants');
          }
          final advanced = find.text('Options avancées');
          await tester.ensureVisible(advanced);
          await _tap(tester, advanced);
          final fiat = find.widgetWithText(
            KitRadioChoice,
            'Garder USD et bitcoin séparés',
          );
          final bitcoin = find.widgetWithText(
            KitRadioChoice,
            'Tout en bitcoin',
          );
          await tester.ensureVisible(bitcoin);
          expect(tester.widget<KitRadioChoice>(fiat).checked, isTrue);
          expect(tester.widget<KitRadioChoice>(bitcoin).checked, isFalse);
          if (theme == KitBrightness.paper) {
            await _capture('new-group-advanced');
          }
          await _tap(tester, bitcoin);
          expect(tester.widget<KitRadioChoice>(bitcoin).checked, isTrue);
          expect(tester.takeException(), isNull);
        } finally {
          await _tearDownTrip(tester, trip);
        }
      },
    );
  }

  testWidgets(
    'group creation at 320 dp and twice text keeps its disabled CTA and reason reachable',
    (tester) async {
      _viewport(tester, const Size(320, 640));
      final trip = (await tester.runAsync(() async {
        final trip = _Trip();
        await trip.create();
        return trip;
      }))!;
      try {
        await _mount(tester, trip, scale: 2);
        await _tap(tester, find.text('Séjour Lisbonne').first);
        await _tap(tester, find.text('Nouveau groupe'));
        final submit = find.widgetWithText(KitTextControl, 'Créer le groupe');
        expect(submit.hitTestable(), findsOneWidget);
        expect(tester.getSize(submit).height, greaterThanOrEqualTo(48));
        expect(tester.widget<KitTextControl>(submit).onTap, isNull);
        expect(
          find.text('Donne un nom à ton groupe.').hitTestable(),
          findsOneWidget,
        );
        await _capture('matrix-320x640-oled-group-2');
        expect(tester.takeException(), isNull);
      } finally {
        await _tearDownTrip(tester, trip);
      }
    },
  );

  for (final (theme, size, scale) in [
    (KitBrightness.paper, const Size(390, 844), 1.0),
    (KitBrightness.oled, const Size(320, 640), 2.0),
  ]) {
    testWidgets(
      '${theme.name} invite keeps Share fixed while the QR and copy scroll',
      (tester) async {
        _viewport(tester, size);
        final trip = (await tester.runAsync(() async {
          final trip = _Trip();
          await trip.seedLisbon(theme);
          return trip;
        }))!;
        final io = _ReminderIo();
        try {
          await _mount(tester, trip, scale: scale, io: io);
          await _tap(tester, find.bySemanticsLabel('Menu'));
          final invite = find.text('Inviter des amis');
          await tester.scrollUntilVisible(
            invite,
            100,
            scrollable: find.byType(Scrollable).last,
          );
          await _tap(tester, invite);
          final pass = find.byType(KitInvitePass);
          await _awaitWidget(tester, pass);
          final share = find.widgetWithText(
            KitTextControl,
            'Partager le lien du groupe',
          );
          final initial = tester.getRect(share);
          expect(initial.height, greaterThanOrEqualTo(48));
          expect(share.hitTestable(), findsOneWidget);
          final qr = find.byType(KitQrCode);
          await Scrollable.ensureVisible(tester.element(qr), alignment: 0.2);
          await tester.pumpAndSettle();
          expect(tester.getRect(share), initial);
          expect(qr.hitTestable(), findsOneWidget);
          await _capture(
            scale == 2 ? 'invite-320-oled-2-qr-scrolled' : 'invite-share',
            redact: tester.getRect(qr),
          );
          final disclosure = find.text('Résumé texte (WhatsApp / Signal)');
          final summaryShare = find.text('Partager le résumé');
          final summary = tester.widget<KitInvitePass>(pass).summary;
          final scrollable = find.byType(Scrollable).last;
          Future<void> reach(Finder target) async {
            await tester.scrollUntilVisible(
              target,
              120,
              scrollable: scrollable,
            );
            await tester.ensureVisible(target);
            await tester.pumpAndSettle();
          }

          Future<void> captureSummary(String state) async {
            final visibleQr = tester
                .getRect(qr)
                .intersect(tester.getRect(scrollable));
            await _capture(
              'invite-summary-$state-${theme.name}',
              redact: visibleQr.isEmpty ? null : visibleQr,
            );
          }

          await reach(disclosure);
          expect(disclosure, findsOneWidget);
          expect(summaryShare, findsNothing);
          expect(find.text(summary), findsNothing);
          await captureSummary('collapsed');
          await _tap(tester, disclosure);
          expect(find.text(summary), findsOneWidget);
          await reach(summaryShare);
          expect(tester.getRect(share), initial);
          await captureSummary('expanded');
          await _tap(tester, summaryShare);
          expect(io.shared.single, summary);
          expect(
            summary,
            isNot(
              contains(tester.widget<KitInvitePass>(pass).invite.link.fragment),
            ),
          );
          await _tap(tester, share);
          expect(
            io.reminders.single ==
                tester.widget<KitInvitePass>(pass).invite.link.toString(),
            isTrue,
          );
          expect(tester.takeException(), isNull);
        } finally {
          await _tearDownTrip(tester, trip);
        }
      },
    );
  }

  testWidgets(
    'named join request survives an interrupted share and a restart until real creator authorization',
    (tester) async {
      _viewport(tester, const Size(390, 844));
      final (author, joined) = (await tester.runAsync(() async {
        final author = _Trip();
        await author.create();
        await author.expense('Train', 7950, _fiat);
        final guest = _Trip(store: _DurableFixtureSecrets());
        guest.group = await guest.workspace.join(
          (await author.workspace.inviteLink(author.group)).fragment,
        );
        await guest.workspace.ledger.merge(
          (await author.workspace.ledger.readOps(author.group))
              .map((row) => row.entry),
        );
        return (author, guest);
      }))!;
      var guest = joined;
      final io = _JoinIo();
      try {
        await _mount(tester, guest, io: io);
        expect(find.text('Train'), findsOneWidget);
        await _tap(tester, find.text('Qui es-tu ?'));
        await _tap(tester, find.text('+ Ajouter mon prénom'));
        await tester.enterText(find.byType(EditableText), 'Inès');
        await _tap(tester, find.text('Continuer'));
        await _awaitWidget(tester, find.text('Demande à envoyer'));
        expect(io.handed, isNull);
        expect(io.copied, isNull);
        expect(
          find.text('Tu peux lire le groupe, mais pas encore y écrire.'),
          findsOneWidget,
        );
        await _capture('join-ready');
        await _tap(tester, find.text('Envoyer la demande'));
        await _awaitWidget(
          tester,
          find.byWidgetPredicate(
            (widget) =>
                widget is KitTextControl &&
                widget.text == 'Envoyer la demande' &&
                widget.onTap != null,
          ),
        );
        expect(find.text('Demande à envoyer'), findsOneWidget);
        expect(find.text('En attente d’autorisation'), findsNothing);
        final saved = (await _drive(
          tester,
          guest.workspace.pendingNamedSlot(guest.group),
        ))!;
        expect(saved.name, 'Inès');
        expect(saved.text == io.handed, isTrue);
        expect(
          await _drive(tester, guest.workspace.relays(guest.group)),
          isEmpty,
        );

        Future<void> restart({required bool unconfirmed}) async {
          await tester.pumpWidget(const SizedBox.shrink());
          final previous = guest;
          final snapshot = (previous.workspace.ledger as MemoryLedgerStore)
              .snapshot();
          await _drive(tester, () async {
            await previous.workspace.dispose();
            await previous.workspace.ledger.close();
            await previous.workspace.syncStore.close();
          }());
          guest = (await tester.runAsync(() async {
            final ledger = MemoryLedgerStore.restore(snapshot);
            return _Trip(ledger: ledger, store: previous.secrets)
              ..group = previous.group;
          }))!;
          await _mount(tester, guest, io: io);
          await _awaitWidget(
            tester,
            find.text(
              unconfirmed ? 'En attente d’autorisation' : 'Demande à envoyer',
            ),
          );
          expect(
            find.text('La réception de la demande n’est pas confirmée.'),
            unconfirmed ? findsOneWidget : findsNothing,
          );
          expect(
            await _drive(tester, guest.workspace.currentMember(guest.group)),
            isNull,
          );
          expect(
            (await _drive(
              tester,
              guest.workspace.pendingNamedSlot(guest.group),
            ))?.member,
            saved.member,
          );
        }

        // A restarted request does not assume the first (dismissed) share sent anything.
        await restart(unconfirmed: false);
        await _tap(tester, find.text('Copier la demande'));
        expect(io.copied == saved.text, isTrue);
        io.shareGate = Completer<JoinRequestShareOutcome>();
        io.handed = null;
        await tester.tap(find.text('Envoyer la demande'));
        for (var frame = 0; frame < 50 && io.handed == null; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)),
          );
        }
        expect(io.handed == saved.text, isTrue);
        // Interrupt the widget with the system share response still outstanding.
        await tester.pumpWidget(const SizedBox.shrink());
        io.shareGate!.complete(JoinRequestShareOutcome.unconfirmed);
        io.shareGate = null;
        await restart(unconfirmed: true);
        io.outcome = JoinRequestShareOutcome.unconfirmed;
        await _tap(tester, find.text('Renvoyer'));
        expect(
          find.text('La réception de la demande n’est pas confirmée.'),
          findsOneWidget,
        );
        await _capture('join-waiting');
        final publicKey = saved.text.split(' ')[1];
        await _drive(tester, () async {
          await author.workspace.authorizeMember(
            author.group,
            saved.member,
            publicKey,
            displayName: saved.name,
          );
          final backup = await author.workspace.exportBackup(author.group);
          await guest.workspace.importBackup(guest.group, backup.bytes);
        }());
        final claim = find.text('Prendre ma place');
        await _awaitWidget(tester, claim.hitTestable());
        expect(
          await _drive(tester, guest.workspace.currentMember(guest.group)),
          isNull,
        );
        await _capture('join-authorized');
        await _tap(tester, claim);
        await _awaitWidget(tester, find.text('Identité confirmée.'));
        expect(
          await _drive(tester, guest.workspace.currentMember(guest.group)),
          saved.member,
        );
        expect(
          await _drive(tester, guest.workspace.pendingMember(guest.group)),
          isNull,
        );
      } finally {
        if (io.shareGate case final gate? when !gate.isCompleted) {
          gate.complete(JoinRequestShareOutcome.dismissed);
        }
        await _tearDownTrip(tester, guest);
        await _drive(tester, author.close());
      }
    },
  );

  testWidgets('the sats explanation is dismissible for the whole session', (
    tester,
  ) async {
    _viewport(tester, const Size(390, 844));
    final trip = (await tester.runAsync(() async {
      final trip = _Trip();
      await trip.seedLisbon(KitBrightness.oled);
      return trip;
    }))!;
    try {
      await _mount(tester, trip);
      final hint = find.text('Les sats sont de petites unités de bitcoin.');
      expect(hint, findsNothing);
      await _tap(tester, find.bySemanticsLabel('Voir les dépenses en bitcoin'));
      await _awaitWidget(tester, hint.hitTestable());
      await _tap(
        tester,
        find.bySemanticsLabel('Masquer l’explication des sats'),
      );
      expect(hint, findsNothing);
      await _tap(tester, find.text('Soldes'));
      expect(hint, findsNothing);
      await _tap(tester, find.text('Dépenses'));
      await _tap(tester, find.bySemanticsLabel('Voir les dépenses en euros'));
      await _tap(tester, find.bySemanticsLabel('Voir les dépenses en bitcoin'));
      expect(hint, findsNothing);
    } finally {
      await _tearDownTrip(tester, trip);
    }
  });

  for (final (size, scale) in [
    (const Size(390, 844), 1.0),
    (const Size(320, 640), 2.0),
  ]) {
    testWidgets(
      'settings keep appearance, language and technical controls accessible at ${size.width} dp / $scale',
      (tester) async {
        _viewport(tester, size);
        final trip = (await tester.runAsync(() async {
          final trip = _Trip();
          await trip.seedLisbon(KitBrightness.oled);
          await trip.workspace.saveUiPreferences(
            brightness: 'oled',
            bitcoinUnit: 'sats',
            languageCode: 'fr',
          );
          return trip;
        }))!;
        try {
          await _mount(tester, trip, scale: scale);
          await _tap(tester, find.bySemanticsLabel('Menu'));
          final appearance = find.widgetWithText(KitSummaryRow, 'Apparence');
          final unit = find.widgetWithText(KitSummaryRow, 'Unité Bitcoin');
          final language = find.widgetWithText(KitSummaryRow, 'Langue');
          for (final row in [appearance, unit, language]) {
            expect(tester.getSize(row).height, greaterThanOrEqualTo(48));
          }
          final colors = [appearance, unit, language].map(
            (row) =>
                (tester.widget<KitSummaryRow>(row).value! as Text).style?.color,
          );
          expect(colors.toSet(), hasLength(1));
          await _capture(
            scale == 2 ? 'matrix-320x640-oled-settings-2' : 'settings',
          );
          if (scale == 2) {
            expect(tester.takeException(), isNull);
            return;
          }
          await _tap(tester, language);
          expect(
            tester
                .widget<KitSummaryRow>(
                  find.widgetWithText(KitSummaryRow, 'Français'),
                )
                .selected,
            isTrue,
          );
          expect(find.byType(KitSummaryRow), findsNWidgets(7));
          await _capture('settings-language');
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          await _tap(tester, find.bySemanticsLabel('Menu'));
          final technical = find.text('Options techniques');
          await tester.scrollUntilVisible(
            technical,
            140,
            scrollable: find.byType(Scrollable).last,
          );
          await _tap(tester, technical);
          expect(find.text('Relais Nostr').hitTestable(), findsOneWidget);
          expect(
            find.text('Autoriser une place').hitTestable(),
            findsOneWidget,
          );
          await _capture('settings-technical');
          expect(tester.takeException(), isNull);
        } finally {
          await _tearDownTrip(tester, trip);
        }
      },
    );
  }

  testWidgets(
    'Bitcoin hero, row Totem and third-party repayment speak their intent',
    (tester) async {
      _viewport(tester, const Size(390, 844));
      final (trip, peer) = (await tester.runAsync(() async {
        final trip = _Trip();
        await trip.create();
        await trip.workspace.saveUiPreferences(
          brightness: 'oled',
          bitcoinUnit: 'sats',
        );
        await trip.expense('Personal', 2300, Pocket.sats, shares: [1]);
        await trip.expense(
          'Third party',
          800,
          Pocket.sats,
          payer: 2,
          shares: [3],
        );
        final peer = _Trip();
        peer.group = await peer.workspace.join(
          (await trip.workspace.inviteLink(trip.group)).fragment,
        );
        await peer.workspace.claim(peer.group, MemberId('m3'));
        await peer.workspace.ledger.merge(
          (await trip.workspace.ledger.readOps(trip.group))
              .map((row) => row.entry),
        );
        await peer.workspace.append(
          peer.group,
          SettlementRecorded(
            settlementId: 'c' * 32,
            payerId: MemberId('m3'),
            payeeId: MemberId('m2'),
            pocket: Pocket.sats,
            amountDischarged: BigInt.from(300),
          ),
        );
        await trip.workspace.ledger.merge(
          (await peer.workspace.ledger.readOps(peer.group))
              .map((row) => row.entry),
        );
        return (trip, peer);
      }))!;
      final semantics = tester.ensureSemantics();
      try {
        await _mount(tester, trip, scale: 2);
        await _tap(tester, find.text('Soldes'));
        await _tap(tester, find.text('Bitcoin').first);
        expect(
          find.bySemanticsLabel(RegExp(r'On te doit.*2\s300 sats.*BTC')),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(RegExp(r'Jules.*Pourquoi ce montant')),
          findsOneWidget,
        );
        final others = find.textContaining('règlement entre amis');
        await tester.scrollUntilVisible(
          others,
          200,
          scrollable: find
              .descendant(
                of: _section(KitTab.balances),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await _tap(tester, others);
        expect(
          find.bySemanticsLabel(RegExp(r'Théo doit 500 sats à Nadia')),
          findsOneWidget,
        );
        final history = find.text('Voir l’historique (1)');
        await tester.scrollUntilVisible(
          history,
          200,
          scrollable: find
              .descendant(
                of: _section(KitTab.balances),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await _tap(tester, history);
        expect(
          find.bySemanticsLabel(
            RegExp(r'Remboursement de Théo à Nadia : 300 sats'),
          ),
          findsOneWidget,
        );
      } finally {
        semantics.dispose();
        await _tearDownTrip(tester, trip);
        await tester.runAsync(peer.close);
      }
    },
  );

  for (final (currency, pocket) in [('EUR', _fiat), ('sats', Pocket.sats)]) {
    for (final (change, adjustment, payer, expected) in [
      ('extinguished', 7950, 1, 0),
      ('reduced', 3950, 1, 4000),
      ('increased', 2000, 0, 9950),
      ('reversed', 9950, 1, -2000),
      ('same amount, replaced request id', 7950, 0, 7950),
    ]) {
      final replaced = change.startsWith('same amount');
      for (final action in ['request', 'copy/share', 'record', 'mark paid']) {
        if (replaced && action == 'request') continue;
        testWidgets(
          'stale $currency $action refuses $change debt after a merge',
          (tester) async {
            _viewport(tester, const Size(390, 844));
            final io = _ReminderIo();
            Future<void> Function()? pull;
            final (trip, peer) = (await tester.runAsync(() async {
              final trip = _Trip(
                synchronizeGroup: (_, {bool force = false}) async {
                  final merge = pull;
                  pull = null;
                  if (merge != null) await merge();
                  return PublishResult.unchanged;
                },
              );
              await trip.create();
              await trip.workspace.saveUiPreferences(
                brightness: KitBrightness.oled.name,
                bitcoinUnit: 'sats',
              );
              await trip.expense('Initial debt', 7950, pocket, shares: [1]);
              if (action == 'copy/share' || replaced) {
                for (final (id, amount) in [
                  ('a', 7950),
                  if (replaced) ('b', 5500),
                ]) {
                  await trip.workspace.append(
                    trip.group,
                    SettlementRequested(
                      requestId: id * 32,
                      creditorId: MemberId('m0'),
                      debtorId: MemberId('m1'),
                      pocket: pocket,
                      amount: BigInt.from(amount),
                    ),
                  );
                }
              }
              final peer = _Trip();
              peer.group = await peer.workspace.join(
                (await trip.workspace.inviteLink(trip.group)).fragment,
              );
              await peer.workspace.claim(peer.group, MemberId('m1'));
              await trip.workspace.ledger.merge(
                (await peer.workspace.ledger.readOps(peer.group))
                    .map((row) => row.entry),
              );
              await peer.workspace.ledger.merge(
                (await trip.workspace.ledger.readOps(trip.group))
                    .map((row) => row.entry),
              );
              return (trip, peer);
            }))!;
            try {
              await _mount(tester, trip, io: io);
              await _tap(tester, find.text('Soldes'));
              if (pocket == Pocket.sats) {
                await _tap(tester, find.text('Bitcoin').first);
              }
              await _tap(tester, find.text('Jules te doit'));
              Finder? staleChoice;
              if (replaced) {
                final entry = switch (action) {
                  'copy/share' => 'Copier / partager un rappel',
                  'record' => 'Détails / Bitcoin',
                  _ => 'Marquer comme payé',
                };
                await _tap(tester, find.text(entry));
                await _awaitWidget(tester, find.text('Quelle demande ?'));
                final rows = find.descendant(
                  of: find.byType(ListView).last,
                  matching: find.widgetWithText(
                    KitAmountRow,
                    'Demande à Jules',
                  ),
                );
                expect(rows, findsNWidgets(2));
                staleChoice = find.byWidget(
                  tester
                      .widgetList<KitAmountRow>(rows)
                      .singleWhere(
                        (row) => row.amount.exactUnits == BigInt.from(7950),
                      ),
                );
              }
              final record = find.byType(KitSettlementRecordSheet);
              final amountField = find
                  .descendant(of: record, matching: find.byType(EditableText))
                  .first;
              final typed = pocket == Pocket.sats ? '2000' : '20,00';
              if (action == 'record') {
                await _tap(
                  tester,
                  staleChoice ?? find.text('Détails / Bitcoin'),
                );
                await _awaitWidget(tester, record);
                await tester.enterText(amountField, typed);
                await tester.testTextInput.receiveAction(TextInputAction.done);
                await tester.pumpAndSettle();
              }
              await tester.runAsync(() async {
                if (replaced) {
                  await peer.workspace.append(
                    peer.group,
                    SettlementRecorded(
                      settlementId: 'f' * 32,
                      payerId: MemberId('m1'),
                      payeeId: MemberId('m0'),
                      pocket: pocket,
                      amountDischarged: BigInt.from(7950),
                      requestId: 'a' * 32,
                    ),
                  );
                }
                await peer.expense(
                  'Synced adjustment',
                  adjustment,
                  pocket,
                  payer: payer,
                  shares: [1 - payer],
                );
                final rows = await peer.workspace.ledger.readOps(peer.group);
                pull = () async {
                  await trip.workspace.ledger.merge(
                    rows.map((row) => row.entry),
                  );
                };
                await trip.workspace.synchronize(trip.group, force: true);
              });
              final changed = await _drive(
                tester,
                trip.workspace.project(trip.group),
              );
              expect(
                changed.netBalancesByPocket[pocket]?[MemberId('m0')] ??
                    BigInt.zero,
                BigInt.from(expected),
              );
              if (replaced) {
                expect(changed.openSettlementRequests.keys, ['b' * 32]);
              }
              final button = switch (action) {
                'request' => 'Demander',
                'copy/share' => 'Copier / partager un rappel',
                'record' => 'Enregistrer le remboursement',
                _ => 'Marquer comme payé',
              };
              if (action == 'record') {
                await _awaitWidget(
                  tester,
                  find.text(
                    'Le règlement a changé ou n’a pas pu être enregistré.',
                  ),
                );
                expect(
                  tester
                      .widget<KitTextControl>(
                        find.widgetWithText(KitTextControl, button),
                      )
                      .onTap,
                  isNull,
                );
              } else {
                await tester.tap(
                  staleChoice ?? find.text(button).hitTestable().last,
                );
              }
              await _awaitWidget(
                tester,
                find.text(
                  'Le règlement a changé ou n’a pas pu être enregistré.',
                ),
              );
              if (action == 'record') {
                expect(record, findsOneWidget);
                expect(
                  tester.widget<EditableText>(amountField).controller.text,
                  typed,
                );
              }
              final projection = await _drive(
                tester,
                trip.workspace.project(trip.group),
              );
              expect(projection.settlements, hasLength(replaced ? 1 : 0));
              expect(
                projection.openSettlementRequests,
                hasLength(action == 'copy/share' || replaced ? 1 : 0),
              );
              if (replaced) {
                expect(projection.openSettlementRequests.keys, ['b' * 32]);
              }
              expect(io.reminders, isEmpty);
              expect(io.shared, isEmpty);
            } finally {
              await _tearDownTrip(tester, trip);
              await tester.runAsync(peer.close);
            }
          },
        );
      }
    }
  }

  for (final theme in KitBrightness.values) {
    for (final (width, height, scale) in [
      (390.0, 844.0, 1.0),
      (360.0, 780.0, 1.3),
      (320.0, 640.0, 1.0),
      (320.0, 640.0, 1.3),
      (320.0, 640.0, 2.0),
    ]) {
      for (final bitcoin in [false, true]) {
        final currency = bitcoin ? 'sats' : 'eur';
        final name =
            'mobile expense ${width.toInt()}x${height.toInt()}-$scale-${theme.name}-$currency';
        testWidgets(name, (tester) async {
          _viewport(tester, Size(width, height));
          final trip = (await tester.runAsync(() async {
            final trip = _Trip();
            await trip.create();
            await trip.workspace.saveUiPreferences(
              brightness: theme.name,
              bitcoinUnit: 'sats',
            );
            return trip;
          }))!;
          final semantics = tester.ensureSemantics();
          try {
            await _mount(tester, trip, scale: scale);
            await _tap(tester, find.bySemanticsLabel('Ajouter une dépense'));
            final entry = find.byType(KitKineticKeypadSheet);
            Finder text(String label) =>
                find.descendant(of: entry, matching: find.text(label));
            if (bitcoin) await _tap(tester, text('Bitcoin'));
            final shortFinish = height <= 700 && scale < 1.5;
            final done = text(shortFinish ? 'Terminer' : 'Terminer la saisie');
            expect(done.hitTestable(), findsOneWidget);
            if (width == 390) {
              expect(
                tester.getCenter(text('Aujourd’hui')).dy,
                closeTo(tester.getCenter(text('Euros')).dy, 2),
              );
            }
            if (shortFinish) {
              expect(
                tester
                    .getRect(find.widgetWithText(KitTextControl, 'Terminer'))
                    .right,
                closeTo(width - 16, 1),
              );
            }
            if (scale == 2) {
              final bitcoinLabel = text('Bitcoin');
              expect(
                tester.getBottomLeft(bitcoinLabel).dy,
                lessThan(tester.getTopLeft(done).dy),
              );
              final keyLabel = bitcoin ? '000' : ',';
              final key = tester.renderObject<RenderParagraph>(text(keyLabel));
              final glyphs = key.getBoxesForSelection(
                TextSelection(baseOffset: 0, extentOffset: keyLabel.length),
              );
              expect(glyphs, hasLength(1));
              expect(glyphs.single.bottom, lessThanOrEqualTo(key.size.height));
              expect(glyphs.single.right, lessThanOrEqualTo(key.size.width));
            }
            final title = bitcoin ? 'Café du port' : 'Brunch à Alfama';
            for (final digit
                in bitcoin
                    ? ['1', '8', '4', '5', '1']
                    : ['4', '8', ',', '6', '0']) {
              await _tap(tester, text(digit));
            }
            await _tap(tester, done);
            expect(text(bitcoin ? '000' : ','), findsNothing);
            expect(text('Pour 4'), findsWidgets);
            expect(
              find.descendant(
                of: entry,
                matching: find.byType(KitParticipantMark),
              ),
              findsOneWidget,
            );
            expect(
              find.descendant(
                of: entry,
                matching: find.byType(KitCategoryIcon),
              ),
              findsOneWidget,
            );
            expect(text('Taux provisoire hors-ligne'), findsNothing);
            if (!bitcoin) {
              expect(find.textContaining('12,15 €/pers.'), findsOneWidget);
            }
            if (width == 360 && scale == 1.3) {
              expect(
                tester.getBottomLeft(text('Aujourd’hui')).dy,
                lessThan(tester.getTopLeft(text('Euros')).dy),
              );
            }
            if (!bitcoin && (width == 390 || (width == 320 && scale == 2))) {
              await _tap(tester, text('Aujourd’hui'));
              expect(find.byType(KitCalendarPickerSheet), findsOneWidget);
              expect(find.text('1er'), findsOneWidget);
              await _capture('calendar-${width.toInt()}-${theme.name}');
              await _tap(tester, find.text('Aujourd’hui').last);
            }
            final editable = find.descendant(
              of: entry,
              matching: find.byType(EditableText),
            );
            final amount = find.byKey(
              const ValueKey('kit-mobile-amount-control'),
            );
            final keypad = find.byKey(const ValueKey('kit-entry-keypad'));
            await tester.ensureVisible(amount);
            await _tap(tester, amount);
            expect(keypad, findsOneWidget);
            await tester.drag(amount, const Offset(0, -56));
            await tester.pumpAndSettle();
            expect(keypad, findsNothing);
            await tester.ensureVisible(amount);
            await _tap(tester, amount);
            if (scale == 1) {
              expect(editable.hitTestable(), findsOneWidget);
            } else {
              await _tap(tester, done);
              await tester.ensureVisible(editable);
            }
            await tester.tap(editable);
            await tester.pump();
            expect(keypad, findsNothing);
            final before = tester.state<EditableTextState>(editable);
            for (final inset in [210.0, 265.0, 0.0]) {
              tester.view.viewInsets = FakeViewPadding(bottom: inset * 3);
              await tester.pump();
              expect(tester.state<EditableTextState>(editable), same(before));
              expect(
                tester.widget<EditableText>(editable).focusNode.hasFocus,
                isTrue,
              );
              expect(tester.testTextInput.hasAnyClients, isTrue);
              tester.testTextInput.enterText(title);
              await tester.pump();
              expect(
                tester.widget<EditableText>(editable).controller.text,
                title,
              );
            }
            await tester.testTextInput.receiveAction(TextInputAction.done);
            await tester.pumpAndSettle();
            await _capture('$name-closed');
            await tester.ensureVisible(amount);
            await _tap(tester, amount);
            await _capture('$name-open');
            final add = text('Ajouter');
            expect(add.hitTestable(), findsOneWidget);
            await tester.tap(add);
            await tester.tap(add);
            await _awaitWidget(tester, find.text('Dépense ajoutée'));
            final projection = await _drive(
              tester,
              trip.workspace.project(trip.group),
            );
            final expense = projection.expenses.single;
            expect(expense.expense.amount, BigInt.from(bitcoin ? 18451 : 4860));
            expect(expense.expense.pocket, bitcoin ? Pocket.sats : _fiat);
            expect(expense.expense.participants, hasLength(4));
            expect(find.text(title).hitTestable(), findsOneWidget);
            expect(
              find.byKey(ValueKey('recent-expense-${expense.rootOpId}')),
              findsOneWidget,
            );
            await _capture('$name-saved');
            expect(tester.takeException(), isNull);
          } finally {
            semantics.dispose();
            await _tearDownTrip(tester, trip);
          }
        });
      }
    }
  }

  testWidgets(
    'mobile expense keeps a failed draft and reveals a backdated retry',
    (tester) async {
      _viewport(tester, const Size(390, 844));
      var fail = false;
      final trip = (await tester.runAsync(() async {
        final trip = _Trip(
          ledger: MemoryLedgerStore(
            persist: (_) async {
              if (fail) throw StateError('Test write rejected');
            },
          ),
        );
        await trip.create();
        for (var i = 0; i < 26; i++) {
          await trip.expense('Earlier fixture $i', 400, _fiat, minutesAgo: i);
        }
        return trip;
      }))!;
      final semantics = tester.ensureSemantics();
      try {
        await _mount(tester, trip, scale: 2);
        await _tap(tester, find.bySemanticsLabel('Ajouter une dépense'));
        final entry = find.byType(KitKineticKeypadSheet);
        Finder text(String label) =>
            find.descendant(of: entry, matching: find.text(label));
        await _tap(tester, text('2'));
        await _tap(tester, text('Terminer la saisie'));
        await _tap(tester, text('Aujourd’hui'));
        await _tap(tester, text('Hier'));
        final editable = find.descendant(
          of: entry,
          matching: find.byType(EditableText),
        );
        await tester.enterText(editable, 'Dépense antérieure');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        fail = true;
        await tester.tap(text('Ajouter'));
        await _awaitWidget(
          tester,
          text('Impossible d’enregistrer la dépense.'),
        );
        final kept = tester.widget<KitKineticKeypadSheet>(entry);
        expect(kept.amount.raw, '2');
        expect(kept.titleController.text, 'Dépense antérieure');
        expect(kept.dateLabel, 'Hier');
        final unchanged = await _drive(
          tester,
          trip.workspace.project(trip.group),
        );
        expect(unchanged.expenses, hasLength(26));
        fail = false;
        await tester.tap(text('Ajouter'));
        await _awaitWidget(tester, find.text('Dépense ajoutée'));
        await _awaitWidget(
          tester,
          find.text('Dépense antérieure').hitTestable(),
        );
        final saved = await _drive(tester, trip.workspace.project(trip.group));
        expect(saved.expenses, hasLength(27));
      } finally {
        fail = false;
        semantics.dispose();
        await _tearDownTrip(tester, trip);
      }
    },
  );

  testWidgets(
    'only fiat in the sats standard shows the provisional entry rate',
    (tester) async {
      _viewport(tester, const Size(390, 844));
      final trip = (await tester.runAsync(() async {
        final trip = _Trip(policy: AccountingPolicy.satsStandardAtT0);
        await trip.create();
        return trip;
      }))!;
      try {
        await _mount(tester, trip);
        await _tap(tester, find.bySemanticsLabel('Ajouter une dépense'));
        final entry = find.byType(KitKineticKeypadSheet);
        Finder text(String label) =>
            find.descendant(of: entry, matching: find.text(label));
        await _tap(tester, text('Euros'));
        await _tap(tester, text('2'));
        final rate = text('Cours provisoire');
        await _awaitWidget(tester, rate);
        final amount = find.byKey(const ValueKey('kit-mobile-amount-control'));
        expect(
          tester.getTopLeft(rate).dy - tester.getBottomLeft(amount).dy,
          inInclusiveRange(8.0, 12.0),
        );
        await _tap(tester, text('Bitcoin'));
        expect(rate, findsNothing);
      } finally {
        await _tearDownTrip(tester, trip);
      }
    },
  );

  for (final theme in KitBrightness.values) {
    testWidgets(
      theme == KitBrightness.oled
          ? 'provisional fiat never masks a posted Bitcoin debt'
          : 'provisional fiat never masks a posted Bitcoin debt (Paper)',
      (tester) async {
        _viewport(tester, const Size(320, 640));
        final trip = (await tester.runAsync(() async {
          final trip = _Trip(policy: AccountingPolicy.satsStandardAtT0);
          await trip.create();
          await trip.workspace.saveUiPreferences(
            brightness: theme.name,
            bitcoinUnit: BitcoinUnit.sats.name,
          );
          await trip.expense('Brunch à Alfama', 4860, _fiat);
          await trip.expense('Café du port', 18451, Pocket.sats, shares: [1]);
          return trip;
        }))!;
        try {
          final projection = (await tester.runAsync(
            () => trip.workspace.project(trip.group),
          ))!;
          expect(projection.provisionalExpenses, hasLength(1));
          expect(projection.netBalancesByPocket[_fiat], isNull);
          final debt = trip.workspace.transfers(projection, Pocket.sats).single;
          expect(debt.amount, BigInt.from(18451));
          await _mount(tester, trip, scale: 2);
          expect(find.text('Solde en attente du cours'), findsOneWidget);
          expect(find.text('Brunch à Alfama').hitTestable(), findsOneWidget);
          final status = find.text('Cours Bitcoin indisponible');
          await _tap(tester, status);
          expect(
            find.textContaining('Les dépenses en attente seront comptées'),
            findsOneWidget,
          );
          await _tap(tester, status);
          await _capture('provisional-320x640-${theme.name}-feed-2');
          await _tap(tester, find.text('Soldes'));
          final seeBitcoin = find.text('Voir les soldes Bitcoin');
          expect(seeBitcoin.hitTestable(), findsOneWidget);
          await _capture('provisional-320x640-${theme.name}-balances-2');
          await _tap(tester, seeBitcoin);
          expect(find.text('Jules te doit'), findsOneWidget);
          expect(find.text('On est quittes.'), findsNothing);
          final row = projection.provisionalExpenses.single;
          final date = DateTime.fromMillisecondsSinceEpoch(
            (row.payload as ExpenseRevision).occurredAtUtcMinute * 60000,
            isUtc: true,
          );
          final finalized = await _drive(tester, () async {
            await trip.workspace.append(
              trip.group,
              ExpenseRateFinalized(
                expenseOpId: row.opId,
                rateSnapshot: demoRate(Currency.eur, date, spot: false),
              ),
            );
            return trip.workspace.project(trip.group);
          }());
          expect(finalized.provisionalExpenses, isEmpty);
          expect(
            finalized.expenses.map((item) => item.effectiveOpId),
            contains(row.opId),
          );
          expect(
            trip.workspace.transfers(finalized, Pocket.sats).length,
            greaterThan(1),
          );
          await _tap(tester, find.text('Dépenses'));
          await _tap(tester, find.text('Euros'));
          for (var i = 0; i < 100 && status.evaluate().isNotEmpty; i++) {
            await tester.pump(const Duration(milliseconds: 16));
            await tester.runAsync(
              () async => Future<void>.delayed(const Duration(milliseconds: 5)),
            );
          }
          expect(find.text('Cours Bitcoin indisponible'), findsNothing);
        } finally {
          await _tearDownTrip(tester, trip);
        }
      },
    );
  }

  testWidgets('only the provisional expense is marked in a mixed fiat feed', (
    tester,
  ) async {
    _viewport(tester, const Size(390, 844));
    final trip = (await tester.runAsync(() async {
      final trip = _Trip(policy: AccountingPolicy.satsStandardAtT0);
      await trip.create();
      await trip.expense('Brunch à Alfama', 4860, _fiat);
      await trip.expense(
        'Marché de Campo',
        3250,
        _fiat,
        payer: 1,
        minutesAgo: 30,
        rate: demoRate(
          Currency.eur,
          DateTime.utc(2026, 6, 13, 11, 30),
          spot: false,
        ),
      );
      return trip;
    }))!;
    try {
      await _mount(tester, trip);
      final rows = tester.widgetList<KitExpenseListTile>(
        find.byType(KitExpenseListTile),
      );
      expect(
        {for (final row in rows) row.title: row.statusLabel},
        {'Brunch à Alfama': 'Cours provisoire', 'Marché de Campo': null},
      );
      await _tap(tester, find.bySemanticsLabel('Rechercher et filtrer'));
      await _tap(tester, find.text('Rechercher'));
      await tester.enterText(find.byType(EditableText).first, 'Alfama');
      await tester.pumpAndSettle();
      final filtered = tester.widget<KitExpenseListTile>(
        find.byType(KitExpenseListTile),
      );
      expect(
        (filtered.title, filtered.statusLabel),
        ('Brunch à Alfama', 'Cours provisoire'),
      );
      final projection = await _drive(
        tester,
        trip.workspace.project(trip.group),
      );
      expect(projection.provisionalExpenses, hasLength(1));
      expect(projection.netBalancesByPocket[_fiat], isNull);
      expect(trip.workspace.transfers(projection, Pocket.sats), isNotEmpty);
    } finally {
      await _tearDownTrip(tester, trip);
    }
  });

  for (final theme in KitBrightness.values) {
    testWidgets(
      '${theme.name}: a posted repayment replaces its preview once and confirmation does not post it again',
      (tester) async {
        _viewport(tester, const Size(390, 844));
        Completer<void>? writeGate;
        Completer<void>? writeEntered;
        final (trip, peer) = (await tester.runAsync(() async {
          final trip = _Trip(
            ledger: MemoryLedgerStore(
              persist: (_) async {
                if (writeEntered case final entered?
                    when !entered.isCompleted) {
                  entered.complete();
                }
                await writeGate?.future;
              },
            ),
          );
          await trip.create();
          await trip.workspace.saveUiPreferences(
            brightness: theme.name,
            bitcoinUnit: BitcoinUnit.sats.name,
          );
          final peer = _Trip();
          peer.group = await peer.workspace.join(
            (await trip.workspace.inviteLink(trip.group)).fragment,
          );
          await peer.workspace.claim(peer.group, MemberId('m1'));
          await trip.workspace.ledger.merge(
            (await peer.workspace.ledger.readOps(peer.group))
                .map((row) => row.entry),
          );
          await trip.expense('Dîner à la terrasse', 7300, _fiat, shares: [1]);
          return (trip, peer);
        }))!;
        try {
          await _mount(tester, trip);
          await _tap(tester, find.text('Soldes'));
          await _tap(tester, find.text('Jules te doit'));
          writeGate = Completer<void>();
          writeEntered = Completer<void>();
          await _tap(tester, find.text('Marquer comme payé'));
          final preview = find.text(
            'Aperçu · remboursement en cours d’enregistrement',
          );
          await _awaitWidget(tester, preview);
          final previewHero = tester.widget<KitPersonalBalance>(
            find.byType(KitPersonalBalance),
          );
          expect(previewHero.balance!.exactUnits, BigInt.zero);
          expect(find.text('On est quittes.'), findsNothing);
          // The hero and the proposals use the same preview.
          expect(find.text('Jules te doit'), findsNothing);
          final before = await _drive(
            tester,
            trip.workspace.project(trip.group),
          );
          expect(before.settlements, isEmpty);
          expect(find.text('Voir l’historique (1)'), findsNothing);
          expect(
            trip.workspace.transfers(before, _fiat).single.amount,
            BigInt.from(7300),
          );
          expect(
            find.byKey(const ValueKey('kit-totem-zero-m1')),
            findsOneWidget,
          );
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.inactive,
          );
          await tester.pump(const Duration(seconds: 1));
          expect(
            trip.workspace.pendingRepayment.active?.status,
            PendingRepaymentStatus.waiting,
          );
          expect(writeEntered.isCompleted, isFalse);
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
          await tester.pump();
          expect(
            trip.workspace.pendingRepayment.active?.status,
            PendingRepaymentStatus.waiting,
          );
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.inactive,
          );
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.hidden,
          );
          expect(
            trip.workspace.pendingRepayment.active?.status,
            PendingRepaymentStatus.writing,
          );
          await _drive(tester, writeEntered.future);
          expect(
            (await _drive(
              tester,
              trip.workspace.project(trip.group),
            )).settlements,
            isEmpty,
          );
          // Paused/detached must not start another write after hidden.
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.paused,
          );
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.detached,
          );
          writeGate.complete();
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
          await _awaitWidget(tester, find.text('Remboursement enregistré'));
          final posted = await _drive(
            tester,
            trip.workspace.project(trip.group),
          );
          expect(posted.settlements, hasLength(1));
          expect(trip.workspace.transfers(posted, _fiat), isEmpty);
          expect(preview, findsNothing);
          expect(find.text('Réception à confirmer'), findsOneWidget);
          expect(find.text('On est quittes.'), findsNothing);
          if (theme == KitBrightness.oled) {
            final history = find.text('Voir l’historique (1)');
            await tester.scrollUntilVisible(
              history,
              150,
              scrollable: find
                  .descendant(
                    of: _section(KitTab.balances),
                    matching: find.byType(Scrollable),
                  )
                  .first,
            );
            await _tap(tester, history);
            final entry = find.byWidgetPredicate(
              (widget) =>
                  widget is KitAmountRow &&
                  widget.title == 'Jules → Toi' &&
                  (widget.subtitle?.startsWith('Noté ·') ?? false),
            );
            await tester.ensureVisible(entry);
            await _tap(tester, entry);
            await _awaitWidget(tester, find.text('Détail du remboursement'));
            await _capture('deferred-posted-history');
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
          }
          await _drive(tester, () async {
            await peer.workspace.ledger.merge(
              (await trip.workspace.ledger.readOps(trip.group))
                  .map((row) => row.entry),
            );
            final cubit = SettlementCubit(peer.workspace, peer.group);
            try {
              await cubit.confirm(posted.settlements.values.single);
            } finally {
              await cubit.close();
            }
            // Open the confirmed journal before the real group widget refreshes.
            final rows = await peer.workspace.ledger.readOps(peer.group);
            await trip.workspace.ledger.merge(rows.map((row) => row.entry));
          }());
          final confirmed = await _drive(
            tester,
            trip.workspace.project(trip.group),
          );
          expect(
            confirmed.settlements.values.single.verificationStatus,
            VerificationStatus.payeeConfirmed,
          );
          expect(confirmed.netBalancesByPocket, posted.netBalancesByPocket);
          await tester.pumpWidget(const SizedBox.shrink());
          await _mount(tester, trip);
          await _tap(tester, find.text('Soldes'));
          expect(find.text('On est quittes.'), findsOneWidget);
          expect(tester.getTopLeft(find.text('On est quittes.')).dx, 16);
          final jules = find.byKey(const ValueKey('kit-totem-settled-m1'));
          final camille = find.byKey(const ValueKey('kit-totem-settled-m0'));
          expect(tester.getTopLeft(jules).dy, tester.getTopLeft(camille).dy);
          expect(find.byKey(const ValueKey('kit-zero-horizon')), findsNothing);
          expect(find.byKey(const ValueKey('kit-totem-bar-m1')), findsNothing);
          final history = find.text('Voir l’historique (1)');
          expect(
            tester
                .getTopLeft(
                  find.ancestor(
                    of: history,
                    matching: find.byType(KitDisclosureControl),
                  ),
                )
                .dx,
            16,
          );
          await _capture('settled-up-${theme.name}');
          await _tap(tester, history);
          expect(find.text('Jules → Toi'), findsOneWidget);
          expect(find.textContaining('Réception confirmée ·'), findsOneWidget);
        } finally {
          if (writeGate case final gate? when !gate.isCompleted) {
            gate.complete();
          }
          await _tearDownTrip(tester, trip);
          await _drive(tester, peer.close());
        }
      },
    );

    for (final (width, height, scale, minimum) in [
      (390.0, 844.0, 1.0, 6),
      (390.0, 844.0, 1.3, 6),
      (390.0, 844.0, 2.0, 2),
      (360.0, 780.0, 1.0, 5),
      (360.0, 780.0, 1.3, 4),
      (360.0, 780.0, 2.0, 2),
      (320.0, 640.0, 1.0, 3),
      (320.0, 640.0, 1.3, 2),
      (320.0, 640.0, 2.0, 1),
    ]) {
      final viewport = '${width.toInt()}x${height.toInt()}';
      final capture =
          (width, scale) == (390.0, 1.0) ||
          (width, scale) == (360.0, 1.3) ||
          (width, scale) == (320.0, 2.0);
      testWidgets(
        '${theme.name} $viewport ${scale}x | full rows, pocket alignment and repayment order',
        (tester) async {
          _viewport(tester, Size(width, height));
          final trip = (await tester.runAsync(() async {
            final trip = _Trip();
            await trip.seedLisbon(theme);
            return trip;
          }))!;
          final semantics = tester.ensureSemantics();
          try {
            await _mount(tester, trip, scale: scale);
            final frame = tester.getRect(_section(KitTab.expenses));
            final tiles = find.byType(KitExpenseListTile);
            final completed = tiles.evaluate().where((tile) {
              final rect = tester.getRect(find.byWidget(tile.widget));
              return rect.top >= frame.top && rect.bottom <= frame.bottom;
            }).length;
            expect(completed, greaterThanOrEqualTo(minimum));
            expect(find.text('On te doit'), findsOneWidget);
            final hero = tester.widget<KitPersonalBalance>(
              find.byType(KitPersonalBalance),
            );
            expect(hero.balance!.sign, isEmpty);
            final otherPocket = find.bySemanticsLabel(
              RegExp(r'Bitcoin · Tu dois .*sats'),
            );
            expect(otherPocket.hitTestable(), findsOneWidget);
            if (width == 390 && scale == 1) {
              final summaryText = find.textContaining('Groupe 397,50 €');
              final otherText = find.textContaining(
                RegExp(r'Bitcoin · Tu dois.*2\s300\ssats'),
                findRichText: true,
              );
              expect(
                tester.getCenter(otherText).dy -
                    tester.getCenter(summaryText).dy,
                inInclusiveRange(30.0, 38.0),
              );
              expect(
                tester.getSize(otherPocket).height,
                greaterThanOrEqualTo(48),
              );
            }
            final feedSelector = tester.getRect(find.byType(KitPocketSelector));
            if (capture) {
              await _capture('matrix-$viewport-${theme.name}-feed-$scale');
            }
            if (capture && width == 390) {
              await _tap(tester, find.text('Pastéis de Belém'));
              expect(find.text('Détail de la dépense'), findsOneWidget);
              expect(find.text('Toi'), findsOneWidget);
              expect(find.text('Payé par toi').hitTestable(), findsOneWidget);
              expect(
                tester
                    .getSize(
                      find.byWidgetPredicate(
                        (widget) =>
                            widget is KitDisclosureControl &&
                            widget.label == 'Plus d’options',
                      ),
                    )
                    .height,
                greaterThanOrEqualTo(48),
              );
              await _capture('expense-detail-${theme.name}');
              await tester.binding.handlePopRoute();
              await tester.pumpAndSettle();
            }
            await _tap(tester, find.text('Soldes'));
            expect(
              tester.getRect(find.byType(KitPocketSelector)),
              feedSelector,
            );
            expect(
              find.bySemanticsLabel('Voir les soldes en euros'),
              findsOneWidget,
            );
            expect(
              find.bySemanticsLabel('Voir les dépenses en euros'),
              findsNothing,
            );
            final heading = find.text('Remboursements');
            final totem = find.byType(KitTotemSculpture);
            if (height <= 700 || scale > 1.3) {
              expect(
                tester.getTopLeft(heading).dy,
                lessThan(tester.getTopLeft(totem).dy),
              );
            } else {
              expect(
                tester.getTopLeft(heading).dy,
                greaterThan(tester.getTopLeft(totem).dy),
              );
            }
            if (capture) {
              await _capture('matrix-$viewport-${theme.name}-balances-$scale');
            }
            if (width == 390 && scale == 1) {
              await _tap(tester, find.text('Dépenses'));
              await _tap(tester, otherPocket);
              expect(find.text('Café du port'), findsOneWidget);
              await _tap(
                tester,
                find.bySemanticsLabel('Voir les dépenses en euros'),
              );
              expect(find.text('Pastéis de Belém'), findsOneWidget);
              await _tap(
                tester,
                find.bySemanticsLabel('Voir les dépenses en bitcoin'),
              );
              expect(find.text('Café du port'), findsOneWidget);
              await _tap(tester, find.text('Soldes'));
              expect(find.text('Tu dois à Jules'), findsOneWidget);
            }
            expect(tester.takeException(), isNull);
          } finally {
            await _tearDownTrip(tester, trip);
            semantics.dispose();
          }
        },
      );
    }
  }
}
