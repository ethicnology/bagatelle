import 'dart:convert';

import 'package:bagatelle/bootstrap.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group/group.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kit/kit.dart';
import 'package:ledger/ledger.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:primitives/primitives.dart';

Future<void> _awaitWidget(WidgetTester tester, Finder finder) async {
  for (var frame = 0; frame < 100 && finder.evaluate().isEmpty; frame++) {
    await tester.pump(const Duration(milliseconds: 16));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
  }
  expect(finder, findsOneWidget);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await _awaitWidget(tester, finder);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the bootstrap spot cache expires the visible sats quote', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final clock = tester.binding.clock;
    final start = clock.now();
    final observedAt = DateTime.utc(2026, 12, 20, 12);
    DateTime now() => observedAt.add(clock.now().difference(start));
    var priceRequests = 0;
    final client = MockClient((request) async {
      expect(
        request.url,
        Uri.parse('https://api.bullbitcoin.com/public/price'),
      );
      final body = jsonDecode(request.body) as Map<String, Object?>;
      expect(body['method'], 'getRate');
      priceRequests++;
      return http.Response(
        jsonEncode({
          'jsonrpc': '2.0',
          'id': body['id'],
          'result': {
            'element': {
              'price': 50000,
              'precision': 0,
              'createdAt': observedAt.toIso8601String(),
            },
          },
        }),
        200,
      );
    });
    final deps = (await tester.runAsync(
      () =>
          AppDependencies.open(inMemory: true, httpClient: client, clock: now),
    ))!;
    try {
      final group = (await tester.runAsync(() async {
        final group = await deps.workspace.create(
          title: 'Spot cache fixture',
          members: [(name: 'Camille', weight: 1), (name: 'Sam', weight: 1)],
          currency: Currency.usd,
          policy: AccountingPolicy.twoPocketFiatPreserved,
        );
        await deps.workspace.append(
          group,
          ExpenseAdded(
            kind: ExpenseKind.expense,
            pocket: Pocket.fiat(Currency.usd),
            amount: BigInt.from(1000),
            payerId: MemberId('m0'),
            participants: [ExpenseShareSpec(memberId: MemberId('m1'))],
            occurredAtUtcMinute: deps.workspace.nowMinute,
            category: ExpenseCategory.transport,
          ),
        );
        // Prime the real pricer cache before the form reads it through bootstrap.
        expect(
          (await deps.pricer.resolveSpot(Currency.usd))?.finality,
          RateFinality.finalized,
        );
        return group;
      }))!;
      expect(priceRequests, 1);

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('fr'),
          localizationsDelegates: BagatelleLocalizations.localizationsDelegates,
          supportedLocales: BagatelleLocalizations.supportedLocales,
          home: GroupScreen(workspace: deps.workspace, initialGroup: group),
        ),
      );
      await _tap(tester, find.text('Soldes'));
      await _tap(tester, find.text('Sam te doit'));
      await _tap(tester, find.text('Détails / Bitcoin'));
      final form = find.byType(KitSettlementRecordSheet);
      Finder action(String text) =>
          find.descendant(of: form, matching: find.text(text));
      await _tap(tester, action('Justificatif de paiement'));
      await _tap(tester, action('En sats · Au cours actuel'));
      final displayedQuote = find.descendant(
        of: find.descendant(
          of: form,
          matching: find.byType(KitFormattedAmount),
        ),
        matching: find.textContaining('cours actuel'),
      );
      await _awaitWidget(tester, displayedQuote);
      KitSettlementRecordSheet sheet() =>
          tester.widget<KitSettlementRecordSheet>(form);
      expect(sheet().nowQuote?.exactUnits, BigInt.from(20000));
      expect(sheet().canRecord, isTrue);
      expect(priceRequests, 1, reason: 'The form used the cached quote');

      // The real cache expires after ten minutes, well before the
      // observation-based thirty-minute fallback used without the wiring.
      final expiresAt = observedAt.add(const Duration(minutes: 10));
      const lastSecond = Duration(seconds: 1);
      await tester.pump(expiresAt.difference(now()) - lastSecond);
      expect(displayedQuote, findsOneWidget);
      expect(sheet().canRecord, isTrue);
      await tester.pump(lastSecond);
      await tester.pump();
      expect(now(), expiresAt);
      expect(displayedQuote, findsNothing);
      expect(sheet().nowQuote, isNull);
      expect(sheet().canRecord, isFalse);
      expect(action('Taux actuel indisponible.'), findsOneWidget);
      expect(priceRequests, 1);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      var closed = false;
      final closing = deps.dispose().whenComplete(() => closed = true);
      for (var frame = 0; frame < 100 && !closed; frame++) {
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
      }
      expect(closed, isTrue, reason: 'App dependencies finish closing');
      await closing;
    }
  });
}
