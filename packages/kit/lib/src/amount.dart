import 'package:flutter/widgets.dart';

import 'theme.dart';

/// Display metadata only; precision is supplied by the pocket's owner.
@immutable
final class KitPocket {
  const KitPocket({
    required this.code,
    required this.symbol,
    required this.spokenUnit,
    required this.decimals,
    this.label,
  }) : assert(decimals >= 0);

  static const sats = KitPocket(
    code: 'sats',
    symbol: 'sats',
    spokenUnit: 'satoshis',
    decimals: 0,
  );
  static const eur = KitPocket(
    code: 'EUR',
    symbol: '€',
    spokenUnit: 'euros',
    decimals: 2,
  );

  final String code;
  final String symbol;
  final String spokenUnit;
  final int decimals;
  final String? label;

  bool get isSats => code == sats.code;
  String get displayLabel => label ?? (symbol == code ? code : '$symbol $code');
}

String _groupDigits(String digits, String separator) {
  final result = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i != 0 && (digits.length - i) % 3 == 0) result.write(separator);
    result.write(digits[i]);
  }
  return result.toString();
}

/// A display-only amount. Construct from exact minor units or a keypad draft.
@immutable
final class KitAmount {
  KitAmount(BigInt units, this.pocket, {bool signed = false})
    : sign = units.isNegative
          ? '−'
          : (signed && units > BigInt.zero ? '+' : ''),
      raw = _formatUnits(units.abs(), pocket.decimals);

  /// [raw] is an unsigned, ungrouped French decimal draft, not a saved amount.
  const KitAmount.draft(this.raw, this.pocket) : sign = '';

  final String raw;
  final String sign;
  final KitPocket pocket;
  bool get hasPositiveAmount =>
      sign != '−' && raw.codeUnits.any((digit) => digit >= 49 && digit <= 57);

  static String _formatUnits(BigInt units, int decimals) {
    final digits = units.toString().padLeft(decimals + 1, '0');
    if (decimals == 0) return digits;
    final split = digits.length - decimals;
    return '${digits.substring(0, split)},${digits.substring(split)}';
  }

  String digits([String separator = '\u202F']) {
    final point = raw.indexOf(',');
    final integer = point == -1 ? raw : raw.substring(0, point);
    return '${_groupDigits(integer.isEmpty ? '0' : integer, separator)}'
        '${point == -1 ? '' : raw.substring(point)}';
  }

  String get spoken => '$sign${digits(' ')} ${pocket.spokenUnit}';
  String get displayUnit => pocket.isSats ? 'sats' : pocket.symbol;
  String get plainText => '$sign${digits()} $displayUnit';
}

class KitFormattedAmount extends StatelessWidget {
  const KitFormattedAmount({
    super.key,
    required this.amount,
    this.style,
    this.prefix,
    this.semanticPrefix,
    this.nominalGlyphAt16 = false,
  });

  final KitAmount amount;
  final TextStyle? style;
  final String? prefix;
  final String? semanticPrefix;
  final bool nominalGlyphAt16;

  static const _textFloor = 11.5;
  static const _markFloor = 16.0;

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final textStyle = type.style(16, weight: 700).merge(style);
    return Semantics(
      label:
          '${semanticPrefix == null ? '' : '$semanticPrefix '}${amount.spoken}',
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scaler = MediaQuery.textScalerOf(context);
          final direction = Directionality.of(context);
          final nominal = textStyle.fontSize!.clamp(
            _textFloor,
            double.infinity,
          );
          final leading = '${prefix ?? ''}${amount.sign}';
          final digits = amount.digits();
          final suffix = '\u00A0${amount.displayUnit}';
          var size = nominal;
          while (true) {
            final markSize = size >= _markFloor
                ? size
                : nominalGlyphAt16 && size == nominal
                ? _markFloor
                : 0.0;
            final useVector =
                amount.pocket.isSats &&
                markSize * scaler.scale(size) / size >= _markFloor;
            final sized = textStyle.copyWith(fontSize: size);
            final painter = TextPainter(
              text: TextSpan(
                text: '$leading$digits${useVector ? '' : suffix}',
                style: sized,
              ),
              textDirection: direction,
              textScaler: scaler,
              maxLines: 1,
            )..layout();
            final width =
                painter.width +
                (useVector ? .46 * markSize * scaler.scale(size) / size : 0);
            final height = painter.height;
            painter.dispose();
            if ((width <= constraints.maxWidth &&
                    height <= constraints.maxHeight) ||
                size == _textFloor) {
              return Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: leading),
                    if (useVector)
                      WidgetSpan(
                        alignment: PlaceholderAlignment.baseline,
                        baseline: TextBaseline.alphabetic,
                        child: KitBitcoinGlyph(
                          fontSize: markSize,
                          color: sized.color,
                        ),
                      ),
                    TextSpan(text: digits),
                    if (!useVector) TextSpan(text: suffix),
                  ],
                ),
                style: sized,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
              );
            }
            size = (size - 1).clamp(_textFloor, nominal);
          }
        },
      ),
    );
  }
}

class KitBitcoinGlyph extends StatelessWidget {
  const KitBitcoinGlyph({super.key, required this.fontSize, this.color});

  final double fontSize;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final ink = color ?? KitTheme.colorsOf(context).ink;
    return ExcludeSemantics(
      child: fontSize < 16
          ? Text(
              'sats',
              style: KitTheme.typeOf(context).style(fontSize, color: ink),
            )
          : CustomPaint(
              size: Size(fontSize * .46, fontSize * .73),
              painter: _BitcoinPainter(ink),
            ),
    );
  }
}

class _BitcoinPainter extends CustomPainter {
  const _BitcoinPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / 12.8, size.height / 20.3)
      ..translate(1.15, 1.15);
    final path = Path()
      ..moveTo(2, 3)
      ..lineTo(2, 15)
      ..moveTo(0, 3)
      ..lineTo(7, 3)
      ..arcToPoint(const Offset(7, 9), radius: const Radius.circular(3))
      ..lineTo(2, 9)
      ..lineTo(7.5, 9)
      ..arcToPoint(const Offset(7.5, 15), radius: const Radius.circular(3))
      ..lineTo(0, 15)
      ..moveTo(4, 0)
      ..lineTo(4, 3)
      ..moveTo(7, 0)
      ..lineTo(7, 3)
      ..moveTo(4, 15)
      ..lineTo(4, 18)
      ..moveTo(7, 15)
      ..lineTo(7, 18);
    canvas
      ..drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.3,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_BitcoinPainter oldDelegate) => color != oldDelegate.color;
}
