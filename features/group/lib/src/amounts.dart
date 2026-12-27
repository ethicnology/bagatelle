import 'package:kit/kit.dart';
import 'package:primitives/primitives.dart';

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

BigInt? parseAmount(String text, Pocket pocket, {bool allowZero = false}) {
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

String verificationLabel(VerificationStatus status) => switch (status) {
  VerificationStatus.none => 'Sans preuve',
  VerificationStatus.unverifiedRef => 'Référence non vérifiée',
  VerificationStatus.preimageVerified => 'Préimage conforme à la facture',
  VerificationStatus.payeeConfirmed => 'Réception confirmée',
  VerificationStatus.contested => 'Paiement contesté',
};
