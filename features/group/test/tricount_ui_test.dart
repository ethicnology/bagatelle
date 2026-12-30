import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show PictureRecorder;

import 'package:decimal/decimal.dart';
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
const _legacyCaptureRoot = String.fromEnvironment(
  'TRICOUNT_LEGACY_CAPTURE_ROOT',
);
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

  for (final theme in [KitBrightness.paper, KitBrightness.oled]) {
    for (final language in ['fr', 'en', 'es', 'ru', 'uk', 'hy']) {
      testWidgets(
        'Tricount preview and identity at 320 / 200% in $language ${theme.name}',
        (tester) async {
          final data = (await tester.runAsync(
            () => tricountFixture(partial: true),
          ))!;
          final test = await _mount(
            tester,
            language: language,
            narrow: true,
            theme: theme,
            fetch: (_, _) async => data,
          );
          try {
            await _tap(tester, test.t.tricountImport);
            await _enter(tester);
            await _tap(tester, test.t.tricountRead);
            await _wait(tester, find.text(test.t.tricountPreview));
            expect(find.text(test.t.tricountToCopy(3, 2)), findsOneWidget);
            expect(
              tester.widget<KitSheetHeader>(find.byType(KitSheetHeader)).onBack,
              isNotNull,
            );
            expect(
              test.t.tricountIncomplete(1),
              isNot(test.t.tricountIncomplete(2)),
            );
            expect(find.byType(EditableText), findsNothing);
            final title = find.text(data.title);
            expect(
              tester.getTopLeft(title).dy,
              greaterThanOrEqualTo(
                tester.getTopLeft(find.byType(ListView).last).dy,
              ),
              reason:
                  'The preview must start at the top after reading the link.',
            );
            await _capture(
              tester,
              '320-$language-${theme.name}-preview',
              comparison: true,
            );
            for (final label in [
              test.t.tricountIncomplete(2),
              test.t.tricountHomonyms,
            ]) {
              final notice = find.text(label);
              if (notice.evaluate().isEmpty) {
                await tester.scrollUntilVisible(
                  notice,
                  130,
                  scrollable: _importScroll,
                );
              }
              expect(notice, findsOneWidget);
            }
            final summary = find.byType(KitSummaryRow);
            for (var i = 0; i < 12 && summary.evaluate().isEmpty; i++) {
              await tester.drag(_importScroll, const Offset(0, -150));
              await tester.pumpAndSettle();
            }
            expect(
              tester.widget<KitSummaryRow>(summary.first).spokenValue,
              contains(test.t.tricountUnconfirmed),
            );
            await _tap(tester, test.t.tricountChoose);
            expect(
              find.widgetWithText(KitRadioChoice, 'Camille'),
              findsOneWidget,
            );
            expect(
              find.widgetWithText(KitRadioChoice, 'Camille 2'),
              findsOneWidget,
            );
            expect(
              find.byKey(const ValueKey('tricount-identity-balance-0')),
              findsOneWidget,
            );
            expect(
              find.byKey(const ValueKey('tricount-identity-balance-1')),
              findsOneWidget,
            );
            final caption = tester.widget<Text>(find.text(data.title));
            expect(caption.style!.fontSize, lessThan(16));
            await _capture(
              tester,
              '320-$language-${theme.name}-identity',
              comparison: true,
            );
            expect(tester.takeException(), isNull);
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
            expect(find.text(test.t.tricountPreview), findsOneWidget);
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
            expect(
              tester
                  .widget<EditableText>(find.byType(EditableText))
                  .controller
                  .text,
              isEmpty,
            );
            expect(await test.workspace.listGroups(), isEmpty);
          } finally {
            await _close(tester, test);
          }
        },
      );
    }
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
        final input = tester.widget<KitTextInput>(find.byType(KitTextInput));
        expect(input.outlined, isTrue);
        expect(input.privateEntry, isTrue);
        expect(find.text(test.t.tricountLink), findsOneWidget);
        expect(find.text('https://tricount.com/…'), findsOneWidget);
        await tester.tap(find.byType(EditableText));
        await tester.pump();
        expect(
          tester
              .widget<EditableText>(find.byType(EditableText))
              .focusNode
              .hasFocus,
          isTrue,
        );
        await _enter(tester, 'not a source link');
        expect(find.text(test.t.tricountInvalid), findsOneWidget);
        await _capture(tester, '03-link-invalid');
        await _enter(tester);
        expect(calls, 0);
        final editable = tester.widget<EditableText>(find.byType(EditableText));
        expect(editable.controller.text, _tokenLink);
        expect(editable.obscureText, isFalse);
        expect(editable.autocorrect, isFalse);
        expect(editable.enableSuggestions, isFalse);
        expect(editable.enableIMEPersonalizedLearning, isFalse);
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
        expect(find.text(test.t.tricountCopied(3, 2)), findsOneWidget);
        expect(find.text(test.t.tricountSkipped(2)), findsOneWidget);
        await _capture(tester, '09-done');
        final group = (await test.workspace.listGroups()).single.groupId;
        expect(await test.workspace.currentMember(group), MemberId('m0'));
        await _tap(tester, test.t.tricountInvite);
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

  testWidgets('preview confirms that captured repayments are included', (
    tester,
  ) async {
    final preview = (await tester.runAsync(() async {
      final data = jsonDecode(
        await File(
          '../../packages/tricount/test/fixtures/city-trip-anonymized.json',
        ).readAsString(),
      ) as Map<String, dynamic>;
      return parseTricountRegistry(
        utf8.encode(jsonEncode(data['Response'][0]['Registry'])),
      );
    }))!;
    final test = await _mount(
      tester,
      language: 'fr',
      fetch: (_, _) async => preview,
    );
    try {
      await _tap(tester, test.t.tricountImport);
      await _enter(tester);
      await _tap(tester, test.t.tricountRead);
      expect(
        find.text('Les remboursements déjà faits sont pris en compte.'),
        findsOneWidget,
      );
    } finally {
      await _close(tester, test);
    }
  });

  testWidgets('version refusal is not a bad link and is not retried', (
    tester,
  ) async {
    var calls = 0;
    final test = await _mount(
      tester,
      language: 'fr',
      narrow: true,
      fetch: (_, _) async {
        calls++;
        throw const TricountException(TricountFailure.appVersionRefused);
      },
    );
    try {
      await _tap(tester, test.t.tricountImport);
      await _enter(tester);
      await _tap(tester, test.t.tricountRead);
      expect(
        find.text(
          "Tricount n'accepte plus cette version de l'import. Mets Bagatelle à jour.",
        ),
        findsOneWidget,
      );
      expect(find.text(test.t.tricountRefused), findsNothing);
      expect(find.text(test.t.tricountRetry), findsNothing);
      expect(calls, 1);
      expect(await test.workspace.listGroups(), isEmpty);
      expect(tester.takeException(), isNull);
    } finally {
      await _close(tester, test);
    }
  });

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
  testWidgets('import from an active group opens the new invitation', (
    tester,
  ) async {
    final fixture = (await tester.runAsync(tricountFixture))!;
    final test = await _mount(
      tester,
      existing: true,
      fetch: (_, _) async => fixture,
    );
    try {
      await _wait(tester, find.byType(AdaptiveScaffold));
      await tester.tap(find.bySemanticsLabel(RegExp('.*Old group.*')).first);
      await tester.pumpAndSettle();
      await _tap(tester, test.t.tricountImport);
      await _enter(tester);
      await _tap(tester, test.t.tricountRead);
      await _tap(tester, test.t.tricountChoose);
      await _tap(tester, 'Camille 2');
      await _tap(tester, test.t.tricountCreate, settle: false);
      await _wait(tester, find.text(test.t.tricountDone));
      await _tap(tester, test.t.tricountInvite);
      await _wait(tester, find.byType(KitQrCode));
      expect(find.text(fixture.title), findsWidgets);
    } finally {
      await _close(tester, test);
    }
  });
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
      expect(find.text(test.t.tricountNoGroup), findsOneWidget);
      expect(
        tester
            .widget<KitTextControl>(
              find.widgetWithText(KitTextControl, test.t.tricountRetry),
            )
            .primary,
        isTrue,
      );
      expect(
        tester
            .widget<KitTextControl>(
              find.widgetWithText(KitTextControl, test.t.tricountClose),
            )
            .primary,
        isFalse,
      );
      expect(await test.workspace.ledger.listGroups(), isEmpty);
      await _capture(tester, '13-creation-failure');
    } finally {
      await _close(tester, test);
    }
  });

  testWidgets('system Back during preparation cancels before route disposal', (
    tester,
  ) async {
    final data = (await tester.runAsync(() => tricountFixture(rows: 5)))!;
    final test = await _mount(tester, fetch: (_, _) async => data);
    try {
      await _tap(tester, test.t.tricountImport);
      await _enter(tester);
      await _tap(tester, test.t.tricountRead);
      await _tap(tester, test.t.tricountChoose);
      await _tap(tester, 'Camille 2');
      await _tap(tester, test.t.tricountCreate, settle: false);
      expect(find.text(test.t.tricountCreating), findsOneWidget);
      await tester.binding.handlePopRoute();
      // Do not advance the dismissal animation while the native worker runs.
      for (var i = 0; i < 120; i++) {
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
      }
      await tester.pumpAndSettle();
      expect(await test.workspace.ledger.listGroups(), isEmpty);
    } finally {
      await _close(tester, test);
    }
  });

  testWidgets(
    'the readable link uses the existing Android sensitive-sheet protection',
    (tester) async {
      const channel = MethodChannel('org.ethicnology.bagatelle/invite_privacy');
      final protections = <bool>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        expect(call.method, 'setProtected');
        protections.add(call.arguments as bool);
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      final test = await _mount(
        tester,
        platform: TargetPlatform.android,
        fetch: (_, _) async => throw StateError('Do not fetch in this test'),
      );
      try {
        await _tap(tester, test.t.tricountImport);
        await _enter(tester);
        final field = tester.widget<EditableText>(find.byType(EditableText));
        expect(field.controller.text, _tokenLink);
        expect(field.obscureText, isFalse);
        expect(protections.last, isTrue);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(protections.last, isFalse);
      } finally {
        await _close(tester, test);
      }
    },
  );

  testWidgets(
    'switching groups during a quote relaunches provisional-rate backfill',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      final secrets = InMemorySecretsStore();
      final blocked = Completer<RateSnapshot?>();
      final requests = <int>[];
      const firstMinute = 29000000;
      const secondMinute = firstMinute + 1;
      final (workspace, first, second) = (await tester.runAsync(() async {
        final workspace = _newWorkspace(
          secrets,
          quote: (currency, minute) async {
            requests.add(minute);
            if (minute == firstMinute) return blocked.future;
            if (requests.where((m) => m == secondMinute).length == 1) {
              return null;
            }
            final time = DateTime.fromMillisecondsSinceEpoch(
              minute * 60000,
              isUtc: true,
            );
            return RateSnapshot(
              btcUsdLeg: RateLeg(
                pair: 'BTC/USD',
                rate: Decimal.fromInt(200000),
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
          },
        );
        Future<GroupId> group(String title, int minute) async {
          final id = await workspace.create(
            title: title,
            members: [(name: 'A', weight: 1), (name: 'B', weight: 1)],
            currency: Currency.eur,
            policy: AccountingPolicy.satsStandardAtT0,
          );
          await workspace.append(
            id,
            ExpenseAdded(
              kind: ExpenseKind.expense,
              pocket: Pocket.fiat(Currency.eur),
              amount: BigInt.from(1000),
              payerId: MemberId('m0'),
              participants: [ExpenseShareSpec(memberId: MemberId('m1'))],
              occurredAtUtcMinute: minute,
            ),
          );
          return id;
        }

        return (
          workspace,
          await group('First group', firstMinute),
          await group('Second group', secondMinute),
        );
      }))!;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: BagatelleLocalizations.localizationsDelegates,
          supportedLocales: BagatelleLocalizations.supportedLocales,
          home: GroupScreen(workspace: workspace, initialGroup: first),
        ),
      );
      await _wait(tester, find.byType(AdaptiveScaffold));
      final test = (
        workspace: workspace,
        secrets: secrets,
        t: BagatelleLocalizations.of(tester.element(find.byType(GroupScreen)))!,
      );
      try {
        expect(
          (await workspace.project(second)).provisionalExpenses,
          hasLength(1),
        );
        await tester.pump(const Duration(seconds: 46));
        expect(requests, [firstMinute]);
        await tester.tap(
          find.bySemanticsLabel(RegExp('.*First group.*')).first,
        );
        await tester.pumpAndSettle();
        await _tap(tester, 'Second group');
        blocked.complete(null);
        // Let the native author check and queued maintenance finish without
        // advancing the clock to the next 45-second maintenance tick.
        for (var i = 0; i < 120 && requests.length < 2; i++) {
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)),
          );
        }
        expect(requests, [firstMinute, secondMinute]);
        await tester.pump(const Duration(seconds: 46));
        for (
          var i = 0;
          i < 150 &&
              (await workspace.project(second)).provisionalExpenses.isNotEmpty;
          i++
        ) {
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)),
          );
        }
        expect(requests, [firstMinute, secondMinute, secondMinute]);
        expect((await workspace.project(second)).provisionalExpenses, isEmpty);
        expect(
          (await workspace.project(first)).provisionalExpenses,
          hasLength(1),
        );
      } finally {
        if (!blocked.isCompleted) blocked.complete(null);
        await _close(tester, test);
      }
    },
  );
  for (final theme in [KitBrightness.paper, KitBrightness.oled]) {
    testWidgets(
      'approved comparator link, clean preview and identity (${theme.name})',
      (tester) async {
        final data = (await tester.runAsync(() => _estuary('clean')))!;
        final response = Completer<TricountPreview>();
        final test = await _mount(
          tester,
          theme: theme,
          pixelRatio: 1,
          fetch: (_, _) => response.future,
        );
        Future<void> capture(String screen) => _capture(
          tester,
          '$screen-implementation-${theme.name}',
          comparison: true,
        );
        try {
          await _tap(tester, test.t.tricountImport);
          await capture('07-link-empty');
          await _enter(tester, 'https://example.invalid/not-a-tricount', false);
          await capture('08-link-invalid');
          await _enter(tester, _estuaryLink, false);
          await capture('09-link-valid-and-notice');
          await _tap(tester, test.t.tricountRead, settle: false);
          await _wait(tester, find.text(test.t.tricountFetching));
          await tester.pump(const Duration(milliseconds: 180));
          await capture('10-fetching');
          response.complete(data);
          await _wait(tester, find.text(test.t.tricountPreview));
          await tester.pumpAndSettle();
          expect(find.text(test.t.tricountCompare), findsOneWidget);
          expect(find.text(test.t.tricountBalances), findsOneWidget);
          final name = find.text('Maëlle');
          final value = find.byType(KitFormattedAmount).first;
          expect(
            tester.getCenter(name).dy,
            closeTo(tester.getCenter(value).dy, 1),
          );
          expect(tester.getTopRight(value).dx, closeTo(344, 1));
          await capture('16-preview-clean');
          await _tap(tester, test.t.tricountChoose);
          await _tap(tester, 'Idris');
          await capture('22-identity');
        } finally {
          await _close(tester, test);
        }
      },
    );

    for (final (scenario, screen) in [
      ('partial', '17-preview-partial'),
      ('large', '18-preview-large'),
      ('zero', '19-preview-zero'),
      ('empty', '20-preview-empty'),
      ('done', '25-done'),
      ('failure', '24-creation-failure'),
    ]) {
      testWidgets('approved comparator $scenario (${theme.name})', (
        tester,
      ) async {
        final data = (await tester.runAsync(() => _estuary(scenario)))!;
        final test = await _mount(
          tester,
          theme: theme,
          pixelRatio: 1,
          failCreate: scenario == 'failure',
          existing: scenario == 'failure',
          fetch: (_, _) async => data,
        );
        Future<void> capture(String name) => _capture(
          tester,
          '$name-implementation-${theme.name}',
          comparison: true,
        );
        try {
          if (scenario == 'failure') {
            await _wait(tester, find.byType(AdaptiveScaffold));
            await tester.tap(
              find.bySemanticsLabel(RegExp('.*Old group.*')).first,
            );
            await tester.pumpAndSettle();
          }
          await _tap(tester, test.t.tricountImport);
          await _enter(tester, _estuaryLink);
          await _tap(tester, test.t.tricountRead);
          if (scenario == 'failure' || scenario == 'done') {
            await _tap(tester, test.t.tricountChoose);
            await _tap(tester, 'Idris');
            await _tap(tester, test.t.tricountCreate, settle: false);
            if (scenario == 'done') {
              await _wait(tester, find.text(test.t.tricountCreating));
              await capture('23-creating');
              await _wait(tester, find.text(test.t.tricountDone));
              expect(find.text(test.t.tricountSkipped(2)), findsOneWidget);
              expect(find.text(test.t.tricountCopied(3, 5)), findsOneWidget);
            } else {
              await _wait(tester, find.text(test.t.tricountFailed));
              expect(find.text(test.t.tricountNoGroup), findsOneWidget);
            }
          } else if (scenario == 'partial') {
            expect(find.text(test.t.tricountIncomplete(2)), findsOneWidget);
            expect(find.text(test.t.tricountPartialBalances), findsOneWidget);
            expect(find.text(test.t.tricountCompare), findsNothing);
          } else if (scenario == 'zero') {
            expect(find.text(test.t.tricountZero), findsOneWidget);
          } else if (scenario == 'empty') {
            expect(find.text(test.t.tricountEmpty), findsOneWidget);
          }
          await tester.pumpAndSettle();
          await capture(screen);
          if (scenario == 'large') {
            await tester.scrollUntilVisible(
              find.text('Iris Salomé des Rives-de-l’Ouest'),
              150,
              scrollable: _importScroll,
            );
            await tester.pumpAndSettle();
            await capture('18b-preview-large-bottom');
          }
          expect(tester.takeException(), isNull);
        } finally {
          await _close(tester, test);
        }
      });
    }
  }
}

const _estuaryLink = 'https://tricount.com/DEMO-ESTUAIRE';

Future<TricountPreview> _estuary(String scenario) {
  final large = scenario == 'large';
  final names = large
      ? [
          'Maëlle Éléonore de la Rive-du-Nord',
          'Idris Alexandre Desmarais',
          'Lou Ambre des Dunes d’Argent',
          'Anouk Céleste de la Pointe',
          'Basile Augustin de Grandpré',
          'Chloé Madeleine de l’Estuaire',
          'Dorian Olivier Bellefontaine',
          'Élias Sacha Montferrand',
          'Farah Joséphine de la Côte',
          'Gabin Félix Armand-Lacour',
          'Héloïse Inès de Rochebrune',
          'Iris Salomé des Rives-de-l’Ouest',
        ]
      : ['Maëlle', 'Idris', 'Lou'];
  Map<String, Object> member(int id) => {
    'RegistryMembershipNonUser': {
      'id': id,
      'uuid': 'estuary-member-$id',
      'alias': {'display_name': names[id]},
      'status': 'ACTIVE',
    },
  };
  var id = 0;
  Map<String, Object> entry(
    String label,
    int day,
    int payer,
    Map<int, int> shares, {
    String currency = 'EUR',
    String kind = 'NORMAL',
    String category = 'GENERAL',
  }) {
    final index = id++;
    Map<String, Object> money(int cents) => {
      'currency': currency,
      'value': '-${cents ~/ 100}.${(cents % 100).toString().padLeft(2, '0')}',
    };
    final total = money(shares.values.fold(0, (sum, value) => sum + value));
    return {
      'RegistryEntry': {
        'id': index,
        'uuid': 'estuary-row-$index',
        'description': label,
        'status': 'ACTIVE',
        'type': 'MANUAL',
        'type_transaction': kind,
        'category': category,
        'date': '2026-05-${day.toString().padLeft(2, '0')}',
        'amount': total,
        'amount_local': total,
        'membership_owned': member(payer),
        'allocations': [
          for (final MapEntry(key: seat, value: cents) in shares.entries)
            {
              'membership': member(seat),
              'type': 'AMOUNT',
              'amount': money(cents),
              'amount_local': money(cents),
            },
        ],
      },
    };
  }

  final rows = [
    if (large)
      for (var i = 0; i < 220; i++)
        entry('Dépense du séjour ${i + 1}', 8 + i ~/ 20, i % names.length, {
          for (var k = 0; k < names.length; k++)
            k: 100 + (i * 13 + k * 37) % 320,
        })
    else if (scenario != 'empty') ...[
      // Keep the prototype’s three ordinary expenses and amounts; split two
      // tickets into ordinary rows so the clean comparator still has five.
      entry('Train de nuit', 8, 0, {0: 1850, 1: 1851}, category: 'TRANSPORT'),
      entry('Train de nuit', 8, 0, {2: 1850}, category: 'TRANSPORT'),
      entry('Courses du marché', 9, 1, {0: 610, 1: 630}, category: 'GROCERIES'),
      entry('Courses du marché', 9, 1, {2: 555}, category: 'GROCERIES'),
      entry('Location de vélos', 10, 2, {
        0: 755,
        1: 745,
        2: 750,
      }, category: 'ACTIVITY'),
    ],
    if (scenario == 'partial') ...[
      entry('Navette de l’île', 9, 1, {0: 450}, currency: 'GBP'),
      entry('Librairie du quai', 10, 2, {1: 700}, currency: 'CHF'),
    ],
    if (scenario == 'done') ...[
      entry('Virement de Lou à Maëlle', 9, 2, {0: 500}, kind: 'BALANCE'),
      entry('Retour des consignes', 10, 1, {
        0: 75,
        1: 75,
        2: 75,
      }, kind: 'INCOME'),
    ],
    if (scenario == 'zero') ...[
      entry('Billet partagé', 11, 1, {0: 1431}),
      entry('Traversée partagée', 11, 2, {0: 905}),
    ],
  ];
  return parseTricountRegistry(
    utf8.encode(
      jsonEncode({
        'title': 'Week-end à l’Estuaire',
        'id': 1,
        'uuid': 'estuary-review',
        'currency': 'EUR',
        'memberships': [for (var i = 0; i < names.length; i++) member(i)],
        'all_registry_entry': rows,
      }),
    ),
  );
}

Finder get _importScroll => find
    .byWidgetPredicate(
      (widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down,
    )
    .last;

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
  KitBrightness theme = KitBrightness.oled,
  double pixelRatio = 2,
  TargetPlatform platform = TargetPlatform.linux,
  required Future<TricountPreview> Function(
    TricountShareLink,
    TricountCancellation,
  )
  fetch,
}) async {
  debugDefaultTargetPlatformOverride = platform;
  final size = narrow ? const Size(320, 844) : const Size(360, 780);
  tester.view.devicePixelRatio = pixelRatio;
  tester.view.physicalSize = size * pixelRatio;
  addTearDown(tester.view.reset);
  final secrets = InMemorySecretsStore();
  var rejectImportWrites = false;
  final workspace = GroupWorkspace(
    ledger: MemoryLedgerStore(),
    secrets: secrets,
    keys: BagatelleKeyManager(secrets),
    syncStore: SyncStore.memory(
      persist: !failCreate
          ? null
          : (values) async {
              if (rejectImportWrites &&
                  values.keys.any((key) => key.startsWith('local-writes/'))) {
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
  rejectImportWrites = failCreate;
  await workspace.saveUiPreferences(
    brightness: theme.name,
    bitcoinUnit: BitcoinUnit.sats.name,
    languageCode: language,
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

Future<void> _enter(
  WidgetTester tester, [
  String value = _tokenLink,
  bool unfocus = true,
]) async {
  await _wait(tester, find.byType(EditableText));
  await tester.enterText(find.byType(EditableText).first, value);
  if (unfocus) FocusManager.instance.primaryFocus?.unfocus();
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
  bool comparison = false,
}) async {
  final root = comparison ? _captureRoot : _legacyCaptureRoot;
  if (root.isEmpty) return;
  await tester.pump();
  if (redact == null) {
    await expectLater(
      find.byKey(_boundary),
      matchesGoldenFile('$root/$name.png'),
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
    await expectLater(safe, matchesGoldenFile('$root/$name.png'));
  } finally {
    safe.dispose();
    picture.dispose();
    image.dispose();
  }
}
