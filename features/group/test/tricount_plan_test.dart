import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:group/src/tricount_import.dart';
import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:sync/sync.dart';
import 'package:tricount/tricount.dart';

import 'tricount_fixture.dart';

final _base = Uri.parse('bagatelle://invite');
final _relays = [
  for (var i = 0; i < 5; i++) Uri.parse('wss://relay$i.example'),
];
final _now = CoarseHlc.utcMinute(DateTime.utc(2026, 12, 29));

void main() {
  test('projects the captured refunds and advances into exact CAD totals', () async {
    final envelope = jsonDecode(
      await File(
        '../../packages/tricount/test/fixtures/moula-research-anonymized.json',
      ).readAsString(),
    ) as Map<String, dynamic>;
    final preview = await parseTricountRegistry(
      utf8.encode(jsonEncode(envelope['Response'][0]['Registry'])),
    );
    final plan = TricountCreationPlan.fromPreview(preview, '1');
    final batch = await buildTricountBatch(plan, _now, _base, _relays);
    addTearDown(batch.clear);
    final projection = GroupProjector.project(
      batch.entries.map((entry) => entry.op),
    );
    final cad = Pocket.fiat(Currency.cad);
    expect(projection.expenses, hasLength(7));
    expect(
      projection.expenses.where((e) => e.expense.kind == ExpenseKind.advance),
      hasLength(2),
    );
    expect(
      projection.expenses.where((e) => e.expense.kind == ExpenseKind.refund),
      hasLength(1),
    );
    expect(projection.netBalancesByPocket[cad], {
      MemberId('m0'): BigInt.from(6867),
      MemberId('m1'): BigInt.from(-5183),
      MemberId('m2'): BigInt.from(-1684),
    });
    expect(
      projection.stayShareByPocket[cad]!.values.fold(
        BigInt.zero,
        (a, b) => a + b,
      ),
      BigInt.from(15051),
    );
  });

  test('manifest preflight uses the exact publication order', () async {
    final plan = TricountCreationPlan.fromPreview(await tricountFixture(), '0');
    final batch = await buildTricountBatch(plan, _now, _base, _relays);
    addTearDown(batch.clear);
    final sorted = LedgerWireCodec.orderedSnapshot(batch.entries);
    final publish = LedgerWireCodec.splitChunks(sorted);
    final preflight = tricountPublicationChunks(sorted.reversed);
    expect(
      preflight.map((chunk) => chunk.bytes),
      publish.map((chunk) => chunk.bytes),
    );
  });

  test(
    'volume that cannot fit import headroom is rejected at planning',
    () async {
      final preview = await tricountFixture(rows: 3900, label: 'x' * 256);
      expect(preview.rows, hasLength(3900));
      expect(
        () => TricountCreationPlan.fromPreview(preview, '0'),
        throwsA(
          isA<TricountImportException>().having(
            (error) => error.reason,
            'reason',
            TricountImportFailure.limits,
          ),
        ),
      );
    },
  );
  test(
    'seats and charter bounds are exact and homonyms keep their identities',
    () async {
      final sixteen = TricountCreationPlan.fromPreview(
        await tricountFixture(members: 16),
        '1',
      );
      expect(sixteen.charter, hasLength(16));
      expect(sixteen.charter.take(2).map((member) => member.localDisplayName), [
        'Camille 2',
        'Camille',
      ]);
      expect(sixteen.charter.first.localDisplayName, 'Camille 2');
      expect(sixteen.rows.first.payer, MemberId('m1'));
      expect(sixteen.rows.first.shares.keys.single, MemberId('m0'));
      final batch = await buildTricountBatch(sixteen, _now, _base, _relays);
      expect(batch.claimKeys, hasLength(15));
      batch.clear();
      final seventeen = await tricountFixture(members: 17);
      expect(
        () => TricountCreationPlan.fromPreview(seventeen, '1'),
        throwsA(
          isA<TricountImportException>().having(
            (error) => error.reason,
            'reason',
            TricountImportFailure.limits,
          ),
        ),
      );
      for (final length in [767, 768, 769]) {
        final names = ['a' * 250, 'b' * 250, 'c' * 250];
        final overhead = utf8.encode(jsonEncode(['', ...names])).length;
        final preview = await tricountFixture(
          names: names,
          title: 't' * (length - overhead),
        );
        if (length > 768) {
          expect(
            () => TricountCreationPlan.fromPreview(preview, '0'),
            throwsA(isA<TricountImportException>()),
          );
        } else {
          final plan = TricountCreationPlan.fromPreview(preview, '0');
          final encoded = await buildTricountBatch(plan, _now, _base, _relays);
          encoded.clear();
        }
      }
    },
  );

  test(
    'homonym names reserve existing labels and fit a full charter',
    () async {
      final reserved = await tricountFixture(
        names: ['Camille', 'Camille', 'Camille 2'],
      );
      expect(tricountDisplayNames(reserved).values, [
        'Camille',
        'Camille 3',
        'Camille 2',
      ]);
      final long = 'é' * 127;
      final names = [long, long, 'Lou'];
      final overhead = utf8.encode(jsonEncode(['', ...names])).length;
      final full = await tricountFixture(
        names: names,
        title: 'x' * (768 - overhead),
      );
      final display = tricountDisplayNames(full);
      expect(display.values.toSet(), hasLength(3));
      expect(display['1'], endsWith(' 2'));
      expect(utf8.encode(display['1']!).length, lessThanOrEqualTo(254));
      final plan = TricountCreationPlan.fromPreview(full, '1');
      expect(plan.charter.first.localDisplayName, display['1']);
      expect(
        plan.balances.values.fold(BigInt.zero, (sum, n) => sum + n),
        BigInt.zero,
      );
    },
  );

  test('label byte boundaries, local noon, and exact JPY and KWD', () async {
    for (final (currency, amount, minor) in [
      ('JPY', '150', 150),
      ('KWD', '1.237', 1237),
    ]) {
      for (final length in [255, 256, 257]) {
        final preview = await tricountFixture(
          label: 'a' * length,
          currency: currency,
          amount: amount,
        );
        final plan = TricountCreationPlan.fromPreview(preview, '1');
        expect(plan.rows.first.amount, BigInt.from(minor));
        expect(
          plan.rows.first.minute,
          CoarseHlc.utcMinute(DateTime(2026, 10, 11, 12)),
        );
        expect(
          utf8.encode(plan.rows.first.label!).length,
          length > 256 ? 256 : length,
        );
        expect(plan.adjustedLabels, length > 256 ? 2 : 0);
      }
    }
  });

  test(
    'zero balances do not admit two offsetting rows with missing parents',
    () async {
      final plan = TricountCreationPlan.fromPreview(
        await tricountFixture(cancelOut: true),
        '0',
      );
      expect(plan.balances.values, everyElement(BigInt.zero));
      final batch = await buildTricountBatch(plan, _now, _base, _relays);
      addTearDown(batch.clear);
      final missing = OpId.fromHex('a' * 64);
      final malformed = [
        batch.entries.first,
        for (final entry in batch.entries.skip(1))
          LedgerOpEntry(
            LedgerOpCodec.sign(
              groupId: batch.group.groupId,
              causalParents: [missing],
              hlc: entry.op.hlc,
              secretKey32: batch.authorKey,
              payload: entry.op.payload,
            ),
            openings: entry.openings,
          ),
      ];
      final projection = GroupProjector.project(
        malformed.map((entry) => entry.op),
      );
      expect(projection.netBalancesByPocket.values, isEmpty);
      await expectLater(
        verifyTricountBatch(plan, malformed),
        throwsA(isA<TricountImportException>()),
      );
    },
  );

  test('benchmark 220 rows by twelve members: bounded and linear', () async {
    final source = await tricountFixture(
      members: 12,
      rows: 220,
      amount: '120',
      everyone: true,
    );
    final plan = TricountCreationPlan.fromPreview(source, '1');
    for (final linear in [false, true]) {
      final elapsed = Stopwatch()..start();
      final batch = await buildTricountBatch(
        plan,
        _now,
        _base,
        _relays,
        benchmarkLinear: linear,
      );
      final buildMs = elapsed.elapsedMilliseconds;
      elapsed.reset();
      final projected = GroupProjector.project(
        batch.entries.map((entry) => entry.op),
      );
      final projectUs = elapsed.elapsedMicroseconds;
      final chunks = LedgerWireCodec.splitChunks(
        LedgerWireCodec.orderedSnapshot(batch.entries),
      );
      expect(projected.expenses, hasLength(220));
      expect(projected.appliedTips, hasLength(linear ? 1 : 8));
      // ignore: avoid_print
      print(
        '${linear ? "genesis+previous" : "8 chains"}: build ${buildMs}ms; '
        'projection ${projectUs}us; chunks=${chunks.length}; bytes='
        '${chunks.fold(0, (total, chunk) => total + chunk.bytes.length)}',
      );
      batch.clear();
    }
  });
}
