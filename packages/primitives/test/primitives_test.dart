import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:decimal/decimal.dart';
import 'package:primitives/primitives.dart';
import 'package:test/test.dart';

void main() {
  test('strict byte codecs are canonical and bytes are copied', () {
    final bytes = Uint8List(32)..[0] = 0xab;
    final value = Bytes32(bytes);
    bytes[0] = 0;
    expect(value.toBytes().first, 0xab);
    value.toBytes()[0] = 0;
    expect(value.toBytes().first, 0xab);
    expect(Bytes32.fromHex(value.toHex()), value);
    expect(Bytes32.fromBase64Url(value.toBase64Url()), value);
    expect(
      () => Bytes32.fromHex(value.toHex().toUpperCase()),
      throwsFormatException,
    );
    expect(
      () => Bytes32.fromBase64Url('${value.toBase64Url()}='),
      throwsFormatException,
    );
    expect(() => decodeBase64Url('AB', length: 1), throwsFormatException);
    expect(() => decodeBase64Url('C+', length: 1), throwsFormatException);
  });

  test('integer wire rejects alternates and signed 64-bit overflow', () {
    for (final value in [
      '0',
      '-1',
      '9007199254740993',
      '9223372036854775807',
      '-9223372036854775808',
    ]) {
      expect(Int64Wire.encode(Int64Wire.parse(value)), value);
    }
    for (final value in ['-0', '+1', '01', '1\n', '１', '1e1']) {
      expect(() => Int64Wire.parse(value), throwsFormatException);
    }
    expect(() => Int64Wire.parse('9223372036854775808'), throwsRangeError);
    expect(() => Int64Wire.parse('-9223372036854775809'), throwsRangeError);
    final large = Int64Wire.parse('9007199254740993');
    if (const bool.fromEnvironment('dart.library.js_interop')) {
      expect(() => Int64Wire.toInt(large), throwsRangeError);
      expect(() => Int64Wire.fromInt(9007199254740992), throwsRangeError);
    } else {
      expect(Int64Wire.fromInt(Int64Wire.toInt(large)), large);
    }
  });

  test('fiat pockets respect ISO decimals and sats have a plain-text unit', () {
    expect(Pocket.sats.currency.code, 'BTC');
    expect(Pocket.sats.decimals, 0);
    expect(Pocket.fiat(Currency.fromCode('CRC')).decimals, 2);
    expect(Pocket.fiat(Currency.jpy).decimals, 0);
    expect(Pocket.fiat(Currency.kwd).decimals, 3);
    expect(() => Pocket.fiat(Currency.sats), throwsArgumentError);
    expect(formatSats(BigInt.from(-7000)), '-7\u202f000 sats');
    expect(formatSats(BigInt.from(2300)), '2\u202f300 sats');
    expect(formatSats(BigInt.zero), '0 sats');
    expect(formatBtc(BigInt.zero), '0,00000000 BTC');
    expect(formatBtc(BigInt.one), '0,00000001 BTC');
    expect(formatBtc(BigInt.from(2300)), '0,00002300 BTC');
    expect(formatBtc(BigInt.from(-2300)), '-0,00002300 BTC');
    expect(formatBtc(BigInt.from(100000000)), '1,00000000 BTC');
    expect(
      formatBtc(BigInt.parse('9007199254740993')),
      '90\u202f071\u202f992,54740993 BTC',
    );
    expect(formatBitcoin(BigInt.from(2300), BitcoinUnit.sats), '2\u202f300 sats');
    expect(formatBitcoin(BigInt.from(2300), BitcoinUnit.btc), '0,00002300 BTC');
    expect(formatBtcDraft(BigInt.from(2300)), '0,000023');
    expect(formatBtcDraft(BigInt.from(100000000)), '1');
    expect(formatBtcDraft(BigInt.one), '0,00000001');
    expect(parseBitcoinDraft('2300', BitcoinUnit.sats), BigInt.from(2300));
    expect(parseBitcoinDraft('2300,5', BitcoinUnit.sats), isNull);
    expect(parseBitcoinDraft('0,000023', BitcoinUnit.btc), BigInt.from(2300));
    expect(parseBitcoinDraft('0,00000001', BitcoinUnit.btc), BigInt.one);
    expect(parseBitcoinDraft('0,000000001', BitcoinUnit.btc), isNull);
    expect(
      parseBitcoinDraft('90071992,54740993', BitcoinUnit.btc),
      BigInt.parse('9007199254740993'),
    );
  });

  test('half-even pricing is symmetric across signed ties and neither leg is rounded', () {
    final rate = _rate('200000000', '1');
    for (final (input, expected) in [
      (1, 0),
      (3, 2),
      (5, 2),
      (7, 4),
      (-1, 0),
      (-3, -2),
      (-5, -2),
      (-7, -4),
    ]) {
      expect(rate.fiatMinorToSatsHalfEven(input, fiatDecimals: 0), expected);
      expect(
        _rate('50000000', '1').satsToFiatMinorHalfEven(input, fiatDecimals: 0),
        expected,
      );
    }
    final realistic = _rate('68321.19', '0.873519');
    expect(realistic.fiatMinorToSatsHalfEven(12345, fiatDecimals: 2), 206854);
    expect(realistic.satsToFiatMinorHalfEven(206854, fiatDecimals: 2), 12345);
    final exact = _rate('50000000', '2');
    final large = Int64Wire.parse('9007199254740993');
    expect(exact.fiatMinorToSatsExact(large, fiatDecimals: 0), large);
    expect(exact.satsToFiatMinorExact(large, fiatDecimals: 0), large);
    expect(() => _rate('0', '1'), throwsArgumentError);
  });

  test('Hamilton tie break is the public scoped hash and does not depend on input order', () {
    final a = MemberId('m0');
    final b = MemberId('m1');
    final c = MemberId('m2');
    final weights = [(a, 1), (b, 1), (c, 1)];
    final one = HamiltonAllocator.allocate(
      scopeId: 'expense:r0',
      total: 1,
      weights: weights,
    );
    expect(one, {a: 1, b: 0, c: 0});
    expect(
      HamiltonAllocator.allocate(
        scopeId: 'expense:r0',
        total: 1,
        weights: weights.reversed,
      ),
      one,
    );
    expect(
      HamiltonAllocator.allocate(
        scopeId: 'expense:r0',
        total: 0,
        weights: weights,
      ).values,
      everyElement(0),
    );
    for (final invalid in [
      <(MemberId, int)>[],
      [(a, 0)],
      [(a, -1)],
      [(a, 1), (a, 2)],
    ]) {
      expect(
        () => HamiltonAllocator.allocate(
          scopeId: 'expense:r0',
          total: 2,
          weights: invalid,
        ),
        throwsArgumentError,
      );
    }
    expect(
      () => HamiltonAllocator.allocate(
        scopeId: 'expense:r0',
        total: -1,
        weights: weights,
      ),
      throwsArgumentError,
    );
  });

  test('Hamilton conserves the total and satisfies quota with large exact intermediates', () {
    final random = Random(120);
    for (var iteration = 0; iteration < 50; iteration++) {
      final total =
          Int64Wire.parse('9007199254740993') +
          BigInt.from(random.nextInt(999));
      final weights = List.generate(
        2 + random.nextInt(20),
        (i) => (MemberId('m$i'), 1 + random.nextInt(999999)),
      );
      final shares = HamiltonAllocator.allocateExact(
        scopeId: 'scope',
        total: total,
        weights: weights,
      );
      expect(shares.values.reduce((a, b) => a + b), total);
      final sum = BigInt.from(weights.fold(0, (sum, entry) => sum + entry.$2));
      for (final (member, weight) in weights) {
        final product = total * BigInt.from(weight);
        final floor = product ~/ sum;
        final ceil = (product + sum - BigInt.one) ~/ sum;
        expect(shares[member], anyOf(floor, ceil));
      }
    }
  });

  test(
    'member IDs are stable, canonical and use the KIT hue and pattern slots',
    () {
      for (final (id, hue, pattern) in [
        ('m0', 0, 0),
        ('m7', 7, 7),
        ('m8', 0, 1),
        ('m63', 7, 6),
        ('m64', 0, 0),
        ('m9007199254740993', 1, 1),
      ]) {
        final member = MemberId(id);
        expect(member.hueSlot, hue);
        expect(member.patternSlot, pattern);
      }
      final member = MemberId('m2');
      expect(MemberCharterEntry(id: member).defaultWeight, 1);
      expect(
        () => MemberCharterEntry(id: member, defaultWeight: 0),
        throwsArgumentError,
      );
      for (final invalid in ['m00', 'm-1', 'M1', 'm1\n']) {
        expect(() => MemberId(invalid), throwsFormatException);
      }
    },
  );

  test('HLC ticks under clock rollback, merges ties and orders equal clocks by op ID', () {
    final local = CoarseHlc(100, 3);
    expect(local.tick(99), CoarseHlc(100, 4));
    expect(local.tick(101), CoarseHlc(101, 0));
    expect(local.receive(CoarseHlc(100, 9), 98), CoarseHlc(100, 10));
    expect(local.receive(CoarseHlc(101, 0), 104), CoarseHlc(104, 0));
    expect(
      CoarseHlc.utcMinute(DateTime.fromMillisecondsSinceEpoch(-1, isUtc: true)),
      -1,
    );
    final low = OpId.fromHex('00' * 32);
    final high = OpId.fromHex('ff' * 32);
    expect(local.compareOp(low, CoarseHlc(100, 3), high), isNegative);
    expect(local.compareOp(high, CoarseHlc(100, 4), low), isNegative);
    expect(
      OpId.hash(utf8.encode('abc')).toHex(),
      'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
    );
  });

  test('commitment payload has version, field byte, u32be length, and exact value bytes', () {
    final value = Uint8List.fromList([0, 0xc3, 0xa9]);
    expect(commitmentPayload(CommitmentFieldId.onChainRef, value), [
      ...utf8.encode('bagatelle.commit.v1'),
      2,
      0,
      0,
      0,
      3,
      0,
      0xc3,
      0xa9,
    ]);
    final long = commitmentPayload(
      CommitmentFieldId.memberAlias,
      Uint8List(256),
    );
    expect(long.sublist(19, 24), [4, 0, 0, 1, 0]);
  });
}

RateSnapshot _rate(String anchor, String forex) {
  final at = DateTime.utc(2026);
  return RateSnapshot(
    btcUsdLeg: RateLeg(
      pair: 'BTC/USD',
      rate: Decimal.parse(anchor),
      source: 'anchor',
      observedAtUtc: at,
    ),
    forexLeg: RateLeg(
      pair: 'USD/EUR',
      rate: Decimal.parse(forex),
      source: 'forex',
      observedAtUtc: at,
    ),
    observedAtUtc: at,
    finality: RateFinality.finalized,
  );
}
