import 'package:flutter/widgets.dart';
import 'package:kit/kit.dart';
import 'package:primitives/primitives.dart';

import 'l10n/app_localizations.dart';

KitPocket kitPocket(Pocket pocket) => switch (pocket.currency) {
  Currency.sats => KitPocket.sats,
  Currency.eur => KitPocket.eur,
  final currency => KitPocket(
    code: currency.code,
    symbol: switch (currency) {
      Currency.usd => r'$',
      Currency.crc => '₡',
      _ => currency.code,
    },
    spokenUnit: currency.code,
    decimals: currency.decimals,
    // Keep selector labels legible when Golos has no colón glyph.
    label: currency == Currency.crc ? currency.code : null,
  ),
};

KitAmount kitAmount(BigInt value, Pocket pocket, {bool signed = false}) =>
    KitAmount(value, kitPocket(pocket), signed: signed);

String quotedSatsDigits(BigInt value, BagatelleLocalizations l10n) {
  final separators = numberSeparatorsForLocale(l10n.localeName);
  return kitAmount(value, Pocket.sats).digits(separators.groupSeparator);
}

BigInt? parseAmount(
  String text,
  Pocket pocket, {
  bool allowZero = false,
  BitcoinUnit bitcoinUnit = BitcoinUnit.sats,
}) {
  if (pocket == Pocket.sats) {
    return parseBitcoinDraft(text, bitcoinUnit, allowZero: allowZero);
  }
  final normalized = text.trim().replaceAll('.', ',');
  if (!RegExp(r'^\d{1,18}(,\d{0,3})?$').hasMatch(normalized)) return null;
  final parts = normalized.split(',');
  if (pocket.decimals == 0 && parts.length != 1) return null;
  final fraction = parts.length == 1 ? '' : parts.last;
  if (fraction.length > pocket.decimals) return null;
  final amount = BigInt.parse(
    parts.first + fraction.padRight(pocket.decimals, '0'),
  );
  try {
    return amount > BigInt.zero || allowZero ? Int64Wire.check(amount) : null;
  } on ArgumentError {
    return null;
  }
}

/// Converts a draft string losslessly when switching between sats and BTC.
/// Preserves invalid text only when the new unit also rejects it.
String convertBitcoinDraft(
  String text, {
  required BitcoinUnit from,
  required BitcoinUnit to,
  String decimalSeparator = ',',
}) {
  if (from == to || text.trim().isEmpty) return text;
  final sats = parseBitcoinDraft(text, from, allowZero: true);
  if (sats == null) {
    return parseBitcoinDraft(text, to, allowZero: true) == null ? text : '';
  }
  return switch (to) {
    BitcoinUnit.sats => sats.toString(),
    BitcoinUnit.btc => formatBtcDraft(sats, decimalSeparator: decimalSeparator),
  };
}

/// Formats exact minor units as an editable draft string.
String formatAmountDraft(
  BigInt units,
  Pocket pocket, {
  BitcoinUnit bitcoinUnit = BitcoinUnit.sats,
  String decimalSeparator = ',',
}) {
  if (pocket == Pocket.sats) {
    return bitcoinUnit == BitcoinUnit.btc
        ? formatBtcDraft(units, decimalSeparator: decimalSeparator)
        : units.toString();
  }
  return KitAmount(
    units,
    kitPocket(pocket),
  ).raw.replaceAll(',', decimalSeparator);
}

String localizedAmountText(
  KitAmount amount,
  BitcoinUnit bitcoinUnit,
  BagatelleLocalizations l10n,
) {
  final separators = numberSeparatorsForLocale(l10n.localeName);
  return amount.plainTextFor(
    bitcoinUnit,
    decimalSeparator: separators.decimalSeparator,
    groupSeparator: separators.groupSeparator,
  );
}

String formatPercentageDigits(
  int points, {
  required String decimalSeparator,
  bool trimZeros = false,
}) {
  final fraction = points % 100;
  final whole = points ~/ 100;
  if (trimZeros && fraction == 0) return '$whole';
  if (trimZeros && fraction % 10 == 0) {
    return '$whole$decimalSeparator${fraction ~/ 10}';
  }
  return '$whole$decimalSeparator${fraction.toString().padLeft(2, '0')}';
}

String verificationLabel(
  VerificationStatus status, [
  BagatelleLocalizations? l10n,
]) {
  final t = l10n ?? lookupBagatelleLocalizations(const Locale('fr'));
  return switch (status) {
    VerificationStatus.none => t.verificationNoProof,
    VerificationStatus.unverifiedRef => t.verificationUnverifiedRef,
    VerificationStatus.preimageVerified => t.verificationPreimage,
    VerificationStatus.payeeConfirmed => t.receiptConfirmed,
    VerificationStatus.contested => t.verificationContested,
  };
}
