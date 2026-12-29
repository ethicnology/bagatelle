final _decimal = RegExp(r'^(-?)([0-9]+)(?:\.([0-9]+))?$');
final _bound = (BigInt.one << 63) - BigInt.one;

/// Parses an exact decimal string, never rounding. Extra zero decimals are
/// harmless (a provider can spell a whole yen amount as `100.00`).
BigInt? parseMinorUnits(String text, int decimals) {
  if (text.length > 32 || decimals < 0 || decimals > 3) return null;
  final match = _decimal.firstMatch(text);
  if (match == null || match.end != text.length) return null;
  var fraction = match[3] ?? '';
  if (fraction.length > decimals) {
    if (fraction.substring(decimals).codeUnits.any((digit) => digit != 48)) {
      return null;
    }
    fraction = fraction.substring(0, decimals);
  }
  final value = BigInt.parse('${match[2]}${fraction.padRight(decimals, '0')}');
  if (value > _bound) return null;
  return match[1] == '-' ? -value : value;
}
