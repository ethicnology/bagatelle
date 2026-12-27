import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:pricer/pricer.dart';
import 'package:primitives/primitives.dart';

const _fiats = [
  Currency.eur,
  Currency.usd,
  Currency.cad,
  Currency.chf,
  Currency.gbp,
  Currency.crc,
  Currency.jpy,
];
const _json = JsonEncoder.withIndent('  ');

Future<void> main() async {
  final client = http.Client();
  try {
    final bull = BullBitcoinPriceClient(client);
    final forex = ForexCascadeClient(client);
    final spot = await bull.getRate();
    final now = DateTime.now().toUtc();
    final hour = DateTime.utc(now.year, now.month, now.day, now.hour);
    final hourMinute =
        hour.millisecondsSinceEpoch ~/ Duration.millisecondsPerMinute;
    final hourlyBtc = await bull.getIndexRateHistory(utcMinute: hourMinute);
    if (hourlyBtc == null ||
        hour.difference(hourlyBtc.observedAtUtc) > const Duration(hours: 1) ||
        hourlyBtc.observedAtUtc.isAfter(hour)) {
      throw StateError('No recent BTC/USD observation for $hour');
    }

    final spotRates = await _rates(forex, spot);
    final hourlyRates = await _rates(forex, hourlyBtc, utcMinute: hourMinute);
    final generated = DateTime.now().toUtc();
    final spotAge = generated.difference(spot.observedAtUtc);
    if (spotAge.isNegative || spotAge > const Duration(hours: 2)) {
      throw StateError('BTC/USD spot observation is outside the feed window');
    }

    final spotEntry = _entry(spot, spotRates);
    final hourlyEntry = {
      'bucketAtUtc': hour.toIso8601String(),
      ..._entry(hourlyBtc, hourlyRates),
    };
    final historyFile = File('web/rates-history.json');
    final history = _previousHours(historyFile, hour)..add(hourlyEntry);
    final metadata = {
      'generatedAtUtc': generated.toIso8601String(),
      'provisional': true,
    };
    await File('web/rates.json')
        .writeAsString('${_json.convert({...metadata, ...spotEntry})}\n');
    await historyFile.writeAsString(
      '${_json.convert({...metadata, 'hourly': history})}\n',
    );
  } finally {
    client.close();
  }
}

Future<Map<String, String>> _rates(
  ForexCascadeClient forex,
  RateLeg btc, {
  int? utcMinute,
}) async {
  final entries = await Future.wait(
    _fiats.map((fiat) async {
      final quote = utcMinute == null
          ? await forex.getSpot(fiat, btcLeg: btc, includeStaticFallback: false)
          : await forex.getHistorical(
              fiat,
              utcMinute: utcMinute,
              btcLeg: btc,
              includeStaticFallback: false,
            );
      if (quote == null) throw StateError('No USD/${fiat.code} observation');
      return MapEntry(fiat.code, quote.leg.rate.toString());
    }),
  );
  return Map.fromEntries(entries);
}

Map<String, Object?> _entry(RateLeg btcLeg, Map<String, String> rates) => {
  'observedAtUtc': btcLeg.observedAtUtc.toIso8601String(),
  'btcUsd': btcLeg.rate.toString(),
  'rates': rates,
};

List<Map<String, Object?>> _previousHours(File file, DateTime hour) {
  if (!file.existsSync()) return [];
  final data = jsonDecode(file.readAsStringSync());
  if (data is! Map<String, Object?> || data['fixture'] == true) return [];
  final entries = data['hourly'];
  if (entries is! List<Object?>) return [];
  final oldest = hour.subtract(const Duration(hours: 23));
  final recent = <DateTime, Map<String, Object?>>{};
  for (final entry in entries.whereType<Map<String, Object?>>()) {
    final quote = StaticRateQuote(entry);
    final observed = quote.observedAtUtc;
    final bucket = quote.bucketAtUtc;
    if (!bucket.isBefore(oldest) &&
        bucket.isBefore(hour) &&
        !observed.isAfter(bucket) &&
        bucket.difference(observed) <= const Duration(hours: 1) &&
        bucket ==
            DateTime.utc(bucket.year, bucket.month, bucket.day, bucket.hour) &&
        quote.btcUsdLeg != null &&
        _fiats.every((fiat) => quote.forexLeg(fiat) != null)) {
      recent[bucket] = entry;
    }
  }
  return [for (final time in recent.keys.toList()..sort()) recent[time]!];
}
