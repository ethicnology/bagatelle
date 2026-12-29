import 'dart:async';
import 'dart:ui' show PictureRecorder;

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group/group.dart';
import 'package:group/src/tricount_import.dart';
import 'package:kit/kit.dart';
import 'package:ledger/ledger.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';
import 'package:sync/sync.dart';
import 'package:tricount/tricount.dart';

import 'tricount_fixture.dart';

const _tokenLink = 'https://tricount.com/$fixtureToken';
const _captureRoot = String.fromEnvironment('TRICOUNT_CAPTURE_ROOT');
const _boundary = ValueKey('tricount-app-capture');

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final (family, file) in [
      ('GolosText', 'GolosText.ttf'),
      ('NotoSansArmenian', 'NotoSansArmenian.ttf'),
    ]) {
      await (FontLoader(
        'packages/kit/$family',
      )..addFont(rootBundle.load('packages/kit/assets/fonts/$file'))).load();
    }
  });

  for (final language in ['fr', 'en', 'es', 'ru', 'uk', 'hy']) {
    testWidgets('Tricount preview and identity at 320 / 200% in $language', (
      tester,
    ) async {
      final data = (await tester.runAsync(
        () => tricountFixture(partial: true),
      ))!;
      final test = await _mount(
        tester,
        language: language,
        narrow: true,
        fetch: (_, _) async => data,
      );
      try {
        await _tap(tester, test.t.tricountImport);
        await _enter(tester);
        await _tap(tester, test.t.tricountRead);
        await _wait(tester, find.text(test.t.tricountPreview));
        expect(find.text(test.t.tricountIncomplete), findsOneWidget);
        expect(find.byType(EditableText), findsNothing);
        final title = find.text(data.title);
        expect(
          tester.getTopLeft(title).dy,
          greaterThanOrEqualTo(
            tester.getTopLeft(find.byType(ListView).last).dy,
          ),
          reason: 'The preview must start at the top after reading the link.',
        );
        await _capture(tester, '320-$language-preview');
        await _tap(tester, test.t.tricountChoose);
        expect(find.byType(KitRadioChoice), findsWidgets);
        await _capture(tester, '320-$language-identity');
        expect(tester.takeException(), isNull);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(await test.workspace.listGroups(), isEmpty);
      } finally {
        await _close(tester, test);
      }
    });
  }

  testWidgets(
    'approved entry, notice, cancel, preview, creation and real invite',
    (tester) async {
      final data = (await tester.runAsync(
        () => tricountFixture(partial: true),
      ))!;
      var response = Completer<TricountPreview>();
      TricountCancellation? request;
      var calls = 0;
      final test = await _mount(
        tester,
        fetch: (link, cancel) {
          calls++;
          request = cancel;
          expect(link.toString(), isNot(contains(fixtureToken)));
          return response.future;
        },
      );
      try {
        await _capture(tester, '01-home');
        await _tap(tester, test.t.tricountImport);
        await _capture(tester, '02-link-empty');
        await _enter(tester, 'not a source link');
        expect(find.text(test.t.tricountInvalid), findsOneWidget);
        await _capture(tester, '03-link-invalid');
        await _enter(tester);
        expect(calls, 0);
        await _capture(tester, '04-link-notice');
        await _tap(tester, test.t.tricountRead, settle: false);
        await _wait(tester, find.text(test.t.tricountFetching));
        await _capture(tester, '05-fetching');
        await _tap(tester, test.t.tricountCancel);
        expect(calls, 1);
        response.completeError(
          const TricountException(TricountFailure.cancelled),
        );
        await tester.pump();
        expect(request, isNotNull);
        expect(await test.workspace.listGroups(), isEmpty);

        response = Completer<TricountPreview>();
        await _tap(tester, test.t.tricountImport);
        await _enter(tester);
        await _tap(tester, test.t.tricountRead, settle: false);
        response.complete(data);
        await _wait(tester, find.text(test.t.tricountPreview));
        await _capture(tester, '06-incomplete-preview');
        await _tap(tester, test.t.tricountChoose);
        await _tap(tester, 'Idris 2');
        await _capture(tester, '07-identity');
        await _tap(tester, test.t.tricountCreate, settle: false);
        await _wait(tester, find.text(test.t.tricountCreating));
        await _capture(tester, '08-creating');
        await _wait(tester, find.text(test.t.tricountDone));
        await _capture(tester, '09-done');
        final group = (await test.workspace.listGroups()).single.groupId;
        expect(await test.workspace.currentMember(group), MemberId('m0'));
        await _tap(tester, test.t.inviteFriends);
        await _wait(tester, find.byType(KitQrCode));
        await tester.pumpAndSettle();
        await _capture(
          tester,
          '10-invite-qr-redacted',
          redact: find.byType(KitQrCode),
        );
        expect(tester.takeException(), isNull);
      } finally {
        await _close(tester, test);
      }
    },
  );

  for (final (reason, file) in [
    (TricountFailure.offline, 'offline'),
    (TricountFailure.timeout, 'timeout'),
    (TricountFailure.refused, 'refused'),
    (TricountFailure.unreadableFormat, 'unreadable'),
    (TricountFailure.unsupportedCurrency, 'currency'),
  ]) {
    testWidgets('fetch failure: $file', (tester) async {
      final test = await _mount(
        tester,
        fetch: (_, _) async => throw TricountException(reason),
      );
      try {
        await _tap(tester, test.t.tricountImport);
        await _enter(tester);
        await _tap(tester, test.t.tricountRead);
        expect(find.text(test.t.tricountChangeLink), findsOneWidget);
        expect(find.text(test.t.tricountCreate), findsNothing);
        await _capture(tester, 'failure-$file');
        expect(await test.workspace.listGroups(), isEmpty);
      } finally {
        await _close(tester, test);
      }
    });
  }

  testWidgets(
    'actual group switcher opens import; empty previews can continue',
    (tester) async {
      final fixture = (await tester.runAsync(() => tricountFixture(rows: 0)))!;
      final test = await _mount(
        tester,
        existing: true,
        fetch: (_, _) async => fixture,
      );
      try {
        await _wait(tester, find.byType(AdaptiveScaffold));
        await tester.tap(find.bySemanticsLabel(RegExp('.*Old group.*')).first);
        await tester.pumpAndSettle();
        await _capture(tester, '11-group-switcher');
        await _tap(tester, test.t.tricountImport);
        await _enter(tester);
        await _tap(tester, test.t.tricountRead);
        expect(find.text(test.t.tricountEmpty), findsOneWidget);
        await _capture(tester, '12-empty-preview');
        await _tap(tester, test.t.tricountChoose);
        expect(find.byType(KitRadioChoice), findsWidgets);
      } finally {
        await _close(tester, test);
      }
    },
  );
  for (final joining in [false, true]) {
    testWidgets(
      '${joining ? 'joining device' : 'importer'} deduplicates T0 lookups and does not backfill hidden',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.linux;
        final quotes = <(Currency, int)>[];
        final (peer, peerSecrets, group) = (await tester.runAsync(() async {
          final ownerSecrets = InMemorySecretsStore();
          Future<RateSnapshot?> quote(Currency currency, int minute) async {
            quotes.add((currency, minute));
            return null;
          }

          final owner = _newWorkspace(
            ownerSecrets,
            quote: joining ? null : quote,
          );
          final secrets = InMemorySecretsStore();
          final peer = joining ? _newWorkspace(secrets, quote: quote) : null;
          try {
            final result = await owner.importTricount(
              await tricountFixture(rows: 20),
              '0',
              cancellation: TricountImportCancellation(),
              onCommit: () {},
            );
            if (peer == null) return (owner, ownerSecrets, result.group);
            final group = await peer.join(
              (await owner.inviteLink(
                result.group,
                targetMemberId: MemberId('m1'),
              )).toString(),
            );
            await peer.ledger.merge(
              (await owner.ledger.readOps(group)).map((row) => row.entry),
            );
            return (peer, secrets, group);
          } finally {
            if (joining) {
              await owner.dispose();
              await owner.ledger.close();
              await owner.syncStore.close();
              owner.secrets.close();
            }
          }
        }))!;
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates:
                BagatelleLocalizations.localizationsDelegates,
            supportedLocales: BagatelleLocalizations.supportedLocales,
            home: GroupScreen(workspace: peer, initialGroup: group),
          ),
        );
        await _wait(tester, find.byType(GroupScreen));
        final test = (
          workspace: peer,
          secrets: peerSecrets,
          t: BagatelleLocalizations.of(
            tester.element(find.byType(GroupScreen)),
          )!,
        );
        try {
          await _wait(tester, find.byType(AdaptiveScaffold));
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.hidden,
          );
          await tester.pump(const Duration(seconds: 46));
          expect(quotes, isEmpty);
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
          await tester.pumpAndSettle();
          expect(quotes, hasLength(1));
          expect(quotes.single.$1, Currency.eur);
        } finally {
          await _close(tester, test);
        }
      },
    );
  }

  testWidgets('failed creation explains there is no group and offers retry', (
    tester,
  ) async {
    final fixture = (await tester.runAsync(tricountFixture))!;
    final test = await _mount(
      tester,
      failCreate: true,
      fetch: (_, _) async => fixture,
    );
    try {
      await _tap(tester, test.t.tricountImport);
      await _enter(tester);
      await _tap(tester, test.t.tricountRead);
      await _tap(tester, test.t.tricountChoose);
      await _tap(tester, 'Idris 2');
      await _tap(tester, test.t.tricountCreate, settle: false);
      await _wait(tester, find.text(test.t.tricountFailed));
      expect(await test.workspace.ledger.listGroups(), isEmpty);
      await _capture(tester, '13-creation-failure');
    } finally {
      await _close(tester, test);
    }
  });
}

GroupWorkspace _newWorkspace(
  InMemorySecretsStore secrets, {
  HistoricalQuote? quote,
}) => GroupWorkspace(
  ledger: MemoryLedgerStore(),
  secrets: secrets,
  keys: BagatelleKeyManager(secrets),
  syncStore: SyncStore.memory(),
  historicalQuote: quote ?? (_, _) async => null,
  spotQuote: (_) async => null,
  inviteBase: Uri.parse('bagatelle://invite'),
);

typedef _Harness = ({
  GroupWorkspace workspace,
  InMemorySecretsStore secrets,
  BagatelleLocalizations t,
});

Future<_Harness> _mount(
  WidgetTester tester, {
  String language = 'fr',
  bool narrow = false,
  bool existing = false,
  bool failCreate = false,
  required Future<TricountPreview> Function(
    TricountShareLink,
    TricountCancellation,
  )
  fetch,
}) async {
  debugDefaultTargetPlatformOverride = TargetPlatform.linux;
  final size = narrow ? const Size(320, 844) : const Size(360, 780);
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = size * 2;
  addTearDown(tester.view.reset);
  final secrets = InMemorySecretsStore();
  final workspace = GroupWorkspace(
    ledger: MemoryLedgerStore(),
    secrets: secrets,
    keys: BagatelleKeyManager(secrets),
    syncStore: SyncStore.memory(
      persist: !failCreate
          ? null
          : (values) async {
              if (values.keys.any((key) => key.startsWith('local-writes/'))) {
                throw StateError('Synthetic failed import');
              }
            },
    ),
    historicalQuote: (_, _) async => null,
    spotQuote: (_) async => null,
    inviteBase: Uri.parse('bagatelle://invite'),
  );
  final initial = !existing
      ? null
      : await _drive(
          tester,
          workspace.create(
            title: 'Old group',
            members: [(name: 'Camille', weight: 1)],
            currency: Currency.eur,
            policy: AccountingPolicy.twoPocketFiatPreserved,
          ),
        );
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: Locale(language),
      localizationsDelegates: BagatelleLocalizations.localizationsDelegates,
      supportedLocales: BagatelleLocalizations.supportedLocales,
      builder: (context, child) => RepaintBoundary(
        key: _boundary,
        child: MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(narrow ? 2 : 1)),
          child: child!,
        ),
      ),
      home: GroupScreen(
        workspace: workspace,
        initialGroup: initial,
        fetchTricount: fetch,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (
    workspace: workspace,
    secrets: secrets,
    t: BagatelleLocalizations.of(tester.element(find.byType(GroupScreen)))!,
  );
}

Future<void> _enter(WidgetTester tester, [String value = _tokenLink]) async {
  await _wait(tester, find.byType(EditableText));
  await tester.enterText(find.byType(EditableText).first, value);
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

Future<void> _tap(
  WidgetTester tester,
  String label, {
  bool settle = true,
}) async {
  final labelFinder = find.text(label);
  if (labelFinder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      labelFinder,
      160,
      scrollable: find
          .byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          )
          .last,
      maxScrolls: 18,
    );
  }
  final control = labelFinder.first;
  await tester.ensureVisible(control);
  await tester.pump();
  await tester.tap(control);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

Future<void> _wait(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 600 && finder.evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 16));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
  }
  expect(finder, findsWidgets);
}

Future<T> _drive<T>(WidgetTester tester, Future<T> pending) async {
  var done = false;
  // Attach an error listener before advancing the fake clock.
  Object? error;
  StackTrace? trace;
  T? result;
  final completion = pending.then<void>(
    (value) {
      result = value;
      done = true;
    },
    onError: (Object problem, StackTrace stack) {
      error = problem;
      trace = stack;
      done = true;
    },
  );
  for (var i = 0; i < 600 && !done; i++) {
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
  }
  expect(done, isTrue);
  await completion;
  if (error case final problem?) Error.throwWithStackTrace(problem, trace!);
  return result as T;
}

Future<void> _close(WidgetTester tester, _Harness harness) async {
  debugDefaultTargetPlatformOverride = null;
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
  var closed = false;
  final closing = (() async {
    await harness.workspace.dispose();
    await harness.workspace.syncStore.close();
    await harness.workspace.ledger.close();
    harness.secrets.close();
  })().whenComplete(() => closed = true);
  for (var i = 0; !closed && i < 100; i++) {
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
  }
  expect(closed, isTrue);
  await closing;
}

Future<void> _capture(
  WidgetTester tester,
  String name, {
  Finder? redact,
}) async {
  if (_captureRoot.isEmpty) return;
  await tester.pump();
  if (redact == null) {
    await expectLater(
      find.byKey(_boundary),
      matchesGoldenFile('$_captureRoot/$name.png'),
    );
    return;
  }
  final box = tester.renderObject<RenderRepaintBoundary>(find.byKey(_boundary));
  final rect = tester.getRect(redact).shift(-box.localToGlobal(Offset.zero));
  final image = box.toImageSync(pixelRatio: 2);
  final recorder = PictureRecorder();
  Canvas(recorder)
    ..drawImage(image, Offset.zero, Paint())
    ..scale(2)
    ..drawRect(rect.inflate(3), Paint()..color = const Color(0xffaaa39a));
  final picture = recorder.endRecording();
  final safe = picture.toImageSync(image.width, image.height);
  try {
    await expectLater(safe, matchesGoldenFile('$_captureRoot/$name.png'));
  } finally {
    safe.dispose();
    picture.dispose();
    image.dispose();
  }
}
