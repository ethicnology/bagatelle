import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:primitives/primitives.dart';
import 'package:test/test.dart';
import 'package:tricount/src/decimal.dart';
import 'package:tricount/tricount.dart';

import 'fixtures.dart';

Future<TricountPreview> preview(
  List<Object?> rows, {
  String currency = 'CAD',
  List<Object?>? members,
}) => parseTricountRegistry(
  bytes(registry(rows: rows, currency: currency, members: members)),
);

void main() {
  test(
    'foreign row and allocation signs cannot contradict the group amounts',
    () async {
      MapJson fx(int id, String local, String allocationLocal) => entry(
        id: id,
        localCurrency: 'USD',
        localAmount: local,
        allocations: [
          allocation(11, '-10.00')
            ..['amount_local'] = money(allocationLocal, 'USD'),
        ],
      );
      final result = await preview([
        fx(20, '6.00', '-6.00'),
        fx(21, '-6.00', '6.00'),
        fx(22, '-6.00', '0.00'),
        fx(23, '-6.00', '-5.99'),
      ]);
      expect(result.rows, hasLength(2));
      expect(result.skipped.map((row) => row.reason), [
        TricountSkipReason.foreignConversion,
        TricountSkipReason.foreignConversion,
      ]);
    },
  );

  test('preview matches the two observed Tricount ledgers', () async {
    Future<TricountPreview> load(String name) async {
      final envelope = jsonDecode(
        await File('test/fixtures/$name-anonymized.json').readAsString(),
      ) as Map<String, dynamic>;
      final registry = envelope['Response'][0]['Registry'];
      return parseTricountRegistry(bytes(registry));
    }

    Map<String, int> integers(Map<String, BigInt> values) =>
        values.map((key, value) => MapEntry(key, value.toInt()));
    final first = await load('moula-research');
    expect(first.skipped, isEmpty);
    expect(integers(first.balances), {'1': 6867, '2': -5183, '3': -1684});
    expect(
      [
        for (final row in first.rows)
          [
            row.title,
            row.kind.name,
            row.payerId,
            row.amount.toInt(),
            integers(row.shares),
          ],
      ],
      [
        [
          'Transfer outward',
          'transfer',
          '1',
          500,
          {'2': 500},
        ],
        [
          'Unequal odd cent',
          'expense',
          '1',
          5551,
          {'1': 1851, '2': 1850, '3': 1850},
        ],
        [
          'Equal odd cent',
          'expense',
          '1',
          1000,
          {'1': 333, '2': 333, '3': 334},
        ],
        [
          'Foreign expense',
          'expense',
          '1',
          1500,
          {'1': 500, '2': 500, '3': 500},
        ],
        [
          'Transfer inward',
          'transfer',
          '2',
          1000,
          {'1': 1000},
        ],
        [
          'Shared receipt',
          'income',
          '1',
          3000,
          {'1': 1000, '2': 1000, '3': 1000},
        ],
        [
          'Unequal dinner',
          'expense',
          '1',
          10000,
          {'1': 6000, '2': 4000},
        ],
      ],
    );
    expect(first.rows.every((row) => row.date.isDayOnly), isTrue);
    expect(first.rows.last.category, TricountCategory.food);

    final second = await load('city-trip');
    expect(second.skipped, isEmpty);
    expect(integers(second.balances), {
      '1': 1450,
      '2': 0,
      '3': 2475,
      '4': -3925,
    });
    expect(
      [
        for (final row in second.rows)
          [
            row.title,
            row.kind.name,
            row.payerId,
            row.amount.toInt(),
            integers(row.shares),
          ],
      ],
      [
        [
          'Transfer inward',
          'transfer',
          '2',
          3125,
          {'1': 3125},
        ],
        [
          'Car expense',
          'expense',
          '3',
          6400,
          {'1': 1600, '2': 1600, '3': 1600, '4': 1600},
        ],
        [
          'Picnic expense',
          'expense',
          '2',
          1300,
          {'1': 325, '2': 325, '3': 325, '4': 325},
        ],
        [
          'Hotel expense',
          'expense',
          '1',
          8500,
          {'1': 2000, '2': 2500, '3': 2000, '4': 2000},
        ],
      ],
    );
  });

  test(
    'production marks unconfirmed transactions and inactive rows separately',
    () async {
      final result = await parseTricountRegistry(
        bytes(
          registry(
            rows: [
              entry(),
              entry(id: 21, transaction: 'BALANCE'),
              entry(id: 22, transaction: 'INCOME', amount: '10.00'),
              entry(id: 23, transaction: 'BALANCE', status: 'UNKNOWN'),
            ],
          ),
        ),
      );
      expect(result.rows, hasLength(1));
      expect(result.hasSkippedRows, isTrue);
      expect(result.skipped.map((row) => row.reason), [
        TricountSkipReason.unconfirmedFormat,
        TricountSkipReason.unconfirmedFormat,
        TricountSkipReason.inactive,
      ]);
      expect(result.balances['10'], BigInt.from(1000));
    },
  );

  test(
    'previews exact signed balances and distinct IDs across all three kinds',
    () async {
      final result = await preview(
        [
          entry(
            allocations: [
              allocation(10, '-6.00'),
              allocation(11, '-4.00', type: 'RATIO', ratio: 0.5),
            ],
          ),
          entry(
            id: 21,
            payer: 11,
            transaction: 'BALANCE',
            amount: '-3.00',
            allocations: [allocation(10, '-3.00'), allocation(11, '0.00')],
          ),
          entry(
            id: 22,
            transaction: 'INCOME',
            amount: '5.00',
            category: 'UNKNOWN',
            allocations: [
              allocation(10, '2.00', type: 'RATIO'),
              allocation(11, '3.00', type: 'RATIO'),
            ],
          ),
        ],
        members: [
          member(10, 'Same'),
          member(11, 'Same', status: 'INACTIVE'),
        ],
      );
      expect(result.registryId, 'synthetic-registry');
      expect(result.currency, Currency.cad);
      expect(result.members.values.map((member) => member.name), [
        'Same',
        'Same',
      ]);
      expect(result.members['11']!.isActive, isFalse);
      expect(result.rows.map((row) => row.kind), TricountRowKind.values);
      expect(result.rows.first.category, TricountCategory.food);
      expect(result.rows.last.category, TricountCategory.general);
      expect(result.rows[1].shares, {'10': BigInt.from(300)});
      expect(result.balances, {
        '10': BigInt.from(-200),
        '11': BigInt.from(200),
      });
      expect(
        result.balances.values.fold(BigInt.zero, (a, b) => a + b),
        BigInt.zero,
      );
      expect(result.hasSkippedRows, isFalse);
      expect(() => result.members.clear(), throwsUnsupportedError);
      expect(() => result.rows.clear(), throwsUnsupportedError);
      expect(() => result.rows.first.shares.clear(), throwsUnsupportedError);
      expect(() => result.balances.clear(), throwsUnsupportedError);
      expect(() => result.skipped.clear(), throwsUnsupportedError);
      for (final object in [
        result,
        ...result.members.values,
        ...result.rows,
        result.rows.first.date,
      ]) {
        expect(object.toString(), isNot(contains('Synthetic')));
        expect(object.toString(), isNot(contains('Same')));
      }
    },
  );

  test(
    'validates only calendar precision that the source actually supplies',
    () async {
      final result = await preview([
        entry(),
        entry(id: 21, date: '2026-10-11 02:00:00.000000'),
        entry(id: 22, date: '2026-10-11T02:00:00-04:00'),
        entry(id: 23, date: '2026-02-30 02:00:00'),
        entry(id: 24, date: '2026-10-11T02:00:00+24:00'),
        entry(id: 25, date: '2026-10-11T02:00:00+00:60'),
      ]);
      expect(result.rows.take(2).map((row) => row.date.isDayOnly), [
        true,
        true,
      ]);
      expect(result.rows.first.date.calendarDay, DateTime.utc(2026, 10, 11));
      expect(result.rows.last.date.instantUtc, DateTime.utc(2026, 10, 11, 6));
      expect(
        result.skipped.map((row) => row.reason),
        List.filled(3, TricountSkipReason.invalidDate),
      );
    },
  );

  test(
    'skips malformed shapes, bad signs, foreign conversion and a missing cent',
    () async {
      final result = await preview([
        entry(),
        entry(id: 21, amount: '10.00'),
        entry(id: 22, allocations: [allocation(11, '10.00')]),
        entry(id: 23, allocations: [allocation(11, '-9.99')]),
        entry(id: 24, payer: 99),
        entry(id: 25, payerUuid: 'other'),
        entry(id: 26, allocations: [allocation(99, '-10')]),
        entry(id: 27, localCurrency: 'EUR'),
        entry(id: 28, localAmount: '-9.99'),
        entry(id: 29, currency: 'XYZ'),
        entry(id: 30, transaction: 'UNKNOWN'),
        entry(id: 31, status: 'DELETED'),
        entry(
          id: 32,
          transaction: 'BALANCE',
          allocations: [allocation(10, '-10')],
        ),
        entry(
          id: 33,
          transaction: 'BALANCE',
          allocations: [allocation(10, '-5'), allocation(11, '-5')],
        ),
        entry(id: 34, transaction: 'INCOME'),
        entry(
          id: 35,
          transaction: 'INCOME',
          amount: '10',
          allocations: [allocation(11, '-10')],
        ),
        entry(id: 36, allocations: [allocation(11, '-10', type: 'UNKNOWN')]),
        entry(id: 37, title: 'x' * 257),
        entry(id: 38, title: 'Bad\u202e title'),
        {'not a row': unsafeText},
      ]);
      expect(result.rows, hasLength(3));
      expect(result.balances, {
        '10': BigInt.from(3000),
        '11': BigInt.from(-3000),
      });
      expect(result.rows.skip(1).every((row) => row.labelAdjusted), isTrue);
      expect(result.hasSkippedRows, isTrue);
      expect(result.skipped.map((row) => row.reason), [
        TricountSkipReason.invalidAmount,
        TricountSkipReason.invalidAllocation,
        TricountSkipReason.unbalancedAllocations,
        TricountSkipReason.unknownPayer,
        TricountSkipReason.unknownPayer,
        TricountSkipReason.invalidAllocation,
        TricountSkipReason.foreignConversion,
        TricountSkipReason.foreignConversion,
        TricountSkipReason.unsupportedCurrency,
        TricountSkipReason.unsupportedTransaction,
        TricountSkipReason.inactive,
        TricountSkipReason.unconfirmedFormat,
        TricountSkipReason.unconfirmedFormat,
        TricountSkipReason.invalidAmount,
        TricountSkipReason.invalidAllocation,
        TricountSkipReason.invalidAllocation,
        TricountSkipReason.invalidStructure,
      ]);
      expect(result.skipped.first.sourceIndex, 2);
      expect(result.skipped.first.title, 'Synthetic dinner');
      expect(result.skipped.first.date!.isDayOnly, isTrue);
      expect(result.skipped.first.currency, Currency.cad);
      expect(result.skipped.last.title, isNull);
      expect(result.skipped.last.toString(), isNot(contains(unsafeText)));
    },
  );

  test('does not choose winners for duplicate row IDs or UUIDs', () async {
    final result = await preview([
      entry(),
      entry(id: 20, uuid: 'different'),
      entry(id: 21, uuid: 'same'),
      entry(id: 22, uuid: 'same'),
      entry(id: 23),
    ]);
    expect(result.rows.single.id, '23');
    expect(
      result.skipped.map((row) => row.reason),
      List.filled(4, TricountSkipReason.duplicateIdentity),
    );
    await expectLater(
      preview([], members: [member(10, 'A'), member(10, 'B')]),
      throwsA(failure(TricountFailure.unreadableFormat)),
    );
  });

  test('supports exact 0, 2 and 3 decimal currencies; checks the 1-place converter', () async {
    for (final (currency, amount, minor, fractionalExcess) in [
      ('JPY', '-10.00', 10, '-10.1'),
      ('EUR', '-10.01', 1001, '-10.001'),
      ('KWD', '-10.011', 10011, '-10.0001'),
    ]) {
      final result = await preview([
        entry(currency: currency, amount: amount),
        entry(id: 21, currency: currency, amount: fractionalExcess),
      ], currency: currency);
      expect(result.rows.single.amount, BigInt.from(minor));
      expect(result.skipped.single.reason, TricountSkipReason.invalidAmount);
    }
    expect(parseMinorUnits('-10.1', 1), BigInt.from(-101));
    expect(parseMinorUnits('-10.10', 1), BigInt.from(-101));
    expect(parseMinorUnits('-10.11', 1), isNull);
    for (final invalid in [
      '1e2',
      ' 1',
      '+1',
      '1,00',
      '1.',
      '-9223372036854775808',
    ]) {
      expect(parseMinorUnits(invalid, 2), isNull);
    }
    for (final unknown in ['XYZ', 'BTC', 'MGA']) {
      await expectLater(
        preview([], currency: unknown),
        throwsA(failure(TricountFailure.unsupportedCurrency)),
      );
    }
  });

  test(
    'rejects hostile or ambiguous documents without echoing source text',
    () async {
      final good = jsonEncode(registry());
      for (final invalid in [
        <int>[255],
        <int>[-1],
        utf8.encode('{"title":"$unsafeText","\\u0074itle":"duplicate"}'),
        utf8.encode(
          good.replaceFirst(
            '"currency":"CAD"',
            '"currency":"CAD","currency":"USD"',
          ),
        ),
        utf8.encode(good.replaceFirst('"id":1', '"id":1e0')),
        utf8.encode(good.replaceFirst('"id":1', '"id":9007199254740993')),
        utf8.encode('{"ignored":${'[' * 34}0${']' * 34}}'),
        utf8.encode('{"broken": "$unsafeText"}ignored'),
        bytes({'memberships': <Object?>[]}),
      ]) {
        await expectLater(
          parseTricountRegistry(invalid),
          throwsA(failure(TricountFailure.unreadableFormat)),
        );
      }
    },
  );

  test(
    'bounds bytes, rows, and members before interpreting accounting',
    () async {
      for (final data in [
        List<int>.filled(4 * 1024 * 1024 + 1, 0),
        bytes(registry(rows: List.filled(10001, null))),
        bytes(
          registry(members: List.generate(65, (i) => member(i, 'Synthetic'))),
        ),
      ]) {
        await expectLater(
          parseTricountRegistry(data),
          throwsA(failure(TricountFailure.tooLarge)),
        );
      }
    },
  );

  test(
    'native 5,000-row preview leaves the calling event loop responsive',
    () async {
      final input = bytes(
        registry(rows: [for (var i = 0; i < 5000; i++) entry(id: 100 + i)]),
      );
      var ticks = 0;
      final timer = Timer.periodic(
        const Duration(milliseconds: 1),
        (_) => ticks++,
      );
      try {
        final result = await parseTricountRegistry(input);
        expect(result.rows, hasLength(5000));
        expect(result.balances['11'], BigInt.from(-5000000));
        expect(ticks, greaterThan(1));
      } finally {
        timer.cancel();
      }
      final cancel = TricountCancellation();
      final parsing = parseTricountRegistry(input, cancellation: cancel);
      cancel.cancel();
      await expectLater(parsing, throwsA(failure(TricountFailure.cancelled)));
    },
    testOn: 'vm',
  );
}
