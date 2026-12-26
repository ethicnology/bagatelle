// ignore_for_file: avoid_print

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pricer/pricer.dart';
import 'package:primitives/primitives.dart';

Future<void> main() async {
  final now = DateTime.utc(2026, 12, 26, 19);
  String? retryAfter;
  var calls = 0;
  final client = MockClient((request) async {
    calls++;
    if (retryAfter case final delay?) {
      return http.Response('', 429, headers: {'retry-after': delay});
    }
    final rpc = jsonDecode(request.body) as Map<String, Object?>;
    return http.Response(
      '{"jsonrpc":"2.0","id":${jsonEncode(rpc['id'])},"result":'
      '{"price":90071992547409931234567,"precision":18,'
      '"createdAt":"2026-12-26T18:29:59Z"}}',
      200,
    );
  });
  final bull = BullBitcoinPriceClient(client, now: () => now);
  final repo = PricerRepository(
    bull: bull,
    forex: ForexCascadeClient(client, now: () => now),
    now: () => now,
  );
  try {
    final quote = await repo.resolveSpot(Currency.usd);
    if (quote?.finality != RateFinality.provisional ||
        quote?.btcUsdLeg.rate.toString() != '90071.992547409931234567') {
      throw StateError('Spot precision or replay finality differs on JS');
    }
    for (final (header, seconds) in [
      ('120', 120),
      ('Sat, 26 Dec 2026 19:30:00 GMT', 1800),
      ('999999999999999999999', 86400),
    ]) {
      retryAfter = header;
      try {
        await bull.getRate();
        throw StateError('Expected HTTP 429');
      } on RateSourceException catch (error) {
        if (error.retryAfter != Duration(seconds: seconds)) rethrow;
      }
    }
    retryAfter = 'Sat, 26 Dec 2026 19:30:00 GMT';
    final minute = now.millisecondsSinceEpoch ~/ 60000;
    final before = calls;
    await Future.wait([
      for (var i = 0; i < 10; i++)
        () async {
          try {
            await repo.resolveHistoricalAtT0(
              Currency.eur,
              utcMinute: minute - i,
            );
          } on RateSourceException {
            // No provisional EUR quote is available.
          }
        }(),
    ]);
    if (calls != before + 1) {
      throw StateError('Distinct history lookups bypassed provider cooldown');
    }
    print(
      'PASS pricer precision, spot replay, Retry-After and provider cooldown',
    );
  } finally {
    client.close();
  }
}
