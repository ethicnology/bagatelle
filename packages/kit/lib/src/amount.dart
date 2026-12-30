import 'package:flutter/widgets.dart';
import 'package:primitives/primitives.dart';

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
    spokenUnit: 'sats',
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

  String spokenIn(BuildContext context, BitcoinUnit unit) =>
      _spokenUnit(KitTheme.stringsOf(context).languageCode, unit);

  String _spokenUnit(String language, BitcoinUnit unit) {
    final code = isSats ? unit.name : this.code;
    return switch ((language, code)) {
      ('ru', 'btc') => 'биткоин',
      ('uk', 'btc') => 'біткоїн',
      ('ru', 'sats') => 'сатоши',
      ('uk', 'sats') => 'сатоші',
      ('hy', 'btc') => 'բիթքոյն',
      ('hy', 'sats') => 'սատոշի',
      ('ru', 'EUR') => 'евро',
      ('uk', 'EUR') => 'євро',
      ('hy', 'EUR') => 'եվրո',
      ('ru', 'USD') => 'доллары США',
      ('uk', 'USD') => 'долари США',
      ('hy', 'USD') => 'ԱՄՆ դոլար',
      ('fr', 'USD') => 'dollars américains',
      ('es', 'USD') => 'dólares estadounidenses',
      ('en', 'USD') => 'US dollars',
      ('ru', 'CAD') => 'канадские доллары',
      ('uk', 'CAD') => 'канадські долари',
      ('hy', 'CAD') => 'կանադական դոլար',
      ('fr', 'CAD') => 'dollars canadiens',
      ('es', 'CAD') => 'dólares canadienses',
      ('en', 'CAD') => 'Canadian dollars',
      ('en', 'CHF') => 'Swiss francs',
      ('fr', 'CHF') => 'francs suisses',
      ('es', 'CHF') => 'francos suizos',
      ('ru', 'CHF') => 'швейцарские франки',
      ('uk', 'CHF') => 'швейцарські франки',
      ('hy', 'CHF') => 'շվեյցարական ֆրանկ',
      ('en', 'GBP') => 'British pounds',
      ('fr', 'GBP') => 'livres sterling',
      ('es', 'GBP') => 'libras esterlinas',
      ('ru', 'GBP') => 'фунты стерлингов',
      ('uk', 'GBP') => 'фунти стерлінгів',
      ('hy', 'GBP') => 'բրիտանական ֆունտ ստեռլինգ',
      ('en', 'CRC') => 'Costa Rican colones',
      ('fr', 'CRC') => 'colóns costariciens',
      ('es', 'CRC') => 'colones costarricenses',
      ('ru', 'CRC') => 'коста-риканские колоны',
      ('uk', 'CRC') => 'костариканські колони',
      ('hy', 'CRC') => 'կոստառիկական կոլոն',
      ('en', 'JPY') => 'Japanese yen',
      ('fr', 'JPY') => 'yens japonais',
      ('es', 'JPY') => 'yenes japoneses',
      ('ru', 'JPY') => 'японские иены',
      ('uk', 'JPY') => 'японські єни',
      ('hy', 'JPY') => 'ճապոնական իեն',
      (_, 'btc') => 'BTC',
      (_, 'sats') => 'sats',
      _ => spokenUnit,
    };
  }
}

String _groupDigits(String digits, String separator) {
  final result = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i != 0 && (digits.length - i) % 3 == 0) result.write(separator);
    result.write(digits[i]);
  }
  return result.toString();
}

double _strokeWeight(TextStyle style) {
  for (final variation in style.fontVariations ?? const <FontVariation>[]) {
    if (variation.axis == 'wght') return variation.value;
  }
  return (style.fontWeight?.value ?? 400).toDouble();
}

/// A display-only amount. Construct from exact minor units or a keypad draft.
@immutable
final class KitAmount {
  KitAmount(BigInt units, this.pocket, {bool signed = false})
    : exactUnits = units,
      sign = units.isNegative
          ? '−'
          : (signed && units > BigInt.zero ? '+' : ''),
      raw = _formatUnits(units.abs(), pocket.decimals);

  /// [raw] is an unsigned, ungrouped decimal draft, not a saved amount.
  const KitAmount.draft(this.raw, this.pocket) : exactUnits = null, sign = '';

  final BigInt? exactUnits;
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

  String _rawFor(BitcoinUnit unit) {
    if (!pocket.isSats || unit == BitcoinUnit.sats) return raw;
    final exact = exactUnits;
    if (exact == null) return raw;
    return _formatUnits(exact.abs(), 8);
  }

  String digitsFor(
    BitcoinUnit unit, [
    String separator = '\u202F',
    String decimalSeparator = ',',
  ]) {
    final source = _rawFor(unit).replaceAll('.', ',');
    final point = source.indexOf(',');
    final integer = point == -1 ? source : source.substring(0, point);
    final fraction = point == -1
        ? ''
        : '$decimalSeparator${source.substring(point + 1)}';
    return '${_groupDigits(integer.isEmpty ? '0' : integer, separator)}'
        '$fraction';
  }

  String digits([String separator = '\u202F', String decimalSeparator = ',']) =>
      digitsFor(BitcoinUnit.sats, separator, decimalSeparator);

  String spokenFor(BitcoinUnit unit, {String decimalSeparator = ','}) {
    final spokenUnit = pocket.isSats
        ? (unit == BitcoinUnit.btc ? 'BTC' : 'sats')
        : pocket.spokenUnit;
    return '$sign${digitsFor(unit, ' ', decimalSeparator)} $spokenUnit';
  }

  String get spoken => spokenFor(BitcoinUnit.sats);

  String spokenIn(BuildContext context) {
    final unit = KitTheme.bitcoinUnitOf(context);
    final strings = KitTheme.stringsOf(context);
    return '$sign${digitsFor(unit, ' ', strings.decimalSeparator)} '
        '${pocket.spokenIn(context, unit)}';
  }

  String displayUnitFor(BitcoinUnit unit) => pocket.isSats
      ? (unit == BitcoinUnit.btc ? 'BTC' : 'sats')
      : pocket.symbol;

  String get displayUnit => displayUnitFor(BitcoinUnit.sats);

  String plainTextFor(
    BitcoinUnit unit, {
    String groupSeparator = '\u202F',
    String decimalSeparator = ',',
  }) =>
      '$sign${digitsFor(unit, groupSeparator, decimalSeparator)} ${displayUnitFor(unit)}';

  String get plainText => plainTextFor(BitcoinUnit.sats);
}

class KitFormattedAmount extends StatelessWidget {
  const KitFormattedAmount({
    super.key,
    required this.amount,
    this.style,
    this.prefix,
    this.semanticPrefix,
    this.suffix,
    this.keepWhole = false,
  });

  final KitAmount amount;
  final TextStyle? style;
  final String? prefix;
  final String? semanticPrefix;
  final String? suffix;
  final bool keepWhole;

  static const _textFloor = 11.5;

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final bitcoinUnit = KitTheme.bitcoinUnitOf(context);
    final strings = KitTheme.stringsOf(context);
    final textStyle = type.style(16, weight: 700).merge(style);
    final spokenPrefix = semanticPrefix ?? prefix?.trim();
    return Semantics(
      label:
          '${spokenPrefix == null ? '' : '$spokenPrefix '}${amount.spokenIn(context)}${suffix ?? ''}',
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
          final digits = amount.digitsFor(
            bitcoinUnit,
            strings.groupSeparator,
            strings.decimalSeparator,
          );
          final useVector = amount.pocket.isSats;
          final isBtc = useVector && bitcoinUnit == BitcoinUnit.btc;
          final beforeDigits = useVector ? '\u202F' : '';
          final afterDigits =
              '${useVector ? '' : '\u00A0${amount.displayUnitFor(bitcoinUnit)}'}${suffix ?? ''}';
          var size = nominal;
          while (true) {
            final sized = textStyle.copyWith(fontSize: size);
            final painter = TextPainter(
              text: TextSpan(
                text: '$leading$beforeDigits$digits$afterDigits',
                style: sized,
              ),
              textDirection: direction,
              textScaler: scaler,
              maxLines: 1,
            )..layout();
            final glyphWidthEm = isBtc
                ? KitBitcoinGlyph._widthEm
                : KitSatoshiGlyph._widthEm;
            final width =
                painter.width +
                (useVector ? glyphWidthEm * scaler.scale(size) : 0);
            final height = painter.height;
            painter.dispose();
            if ((width <= constraints.maxWidth &&
                    height <= constraints.maxHeight) ||
                size == _textFloor) {
              final text = Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: leading),
                    if (useVector)
                      WidgetSpan(
                        alignment: PlaceholderAlignment.aboveBaseline,
                        baseline: TextBaseline.alphabetic,
                        child: isBtc
                            ? KitBitcoinGlyph(
                                fontSize: size,
                                color: sized.color,
                              )
                            : KitSatoshiGlyph(
                                fontSize: size,
                                weight: _strokeWeight(sized),
                                color: sized.color,
                              ),
                      ),
                    TextSpan(text: '$beforeDigits$digits$afterDigits'),
                  ],
                ),
                style: sized,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
              );
              return keepWhole && width > constraints.maxWidth
                  ? FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: text,
                    )
                  : text;
            }
            size = (size - 1).clamp(_textFloor, nominal);
          }
        },
      ),
    );
  }
}

/// A pocket selector label, with a decorative satoshi or BTC mark when applicable.
class KitPocketLabel extends StatelessWidget {
  const KitPocketLabel(this.pocket, {super.key, this.style, this.prefix = ''});

  final KitPocket pocket;
  final TextStyle? style;
  final String prefix;

  @override
  Widget build(BuildContext context) {
    final textStyle = KitTheme.typeOf(context).body.merge(style);
    if (!pocket.isSats) {
      return Text('$prefix${pocket.displayLabel}', style: textStyle);
    }
    final isBtc = KitTheme.bitcoinUnitOf(context) == BitcoinUnit.btc;
    final unitCode = isBtc ? 'BTC' : pocket.code;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: prefix),
          WidgetSpan(
            alignment: PlaceholderAlignment.aboveBaseline,
            baseline: TextBaseline.alphabetic,
            child: isBtc
                ? KitBitcoinGlyph(
                    fontSize: textStyle.fontSize!,
                    color: textStyle.color,
                  )
                : KitSatoshiGlyph(
                    fontSize: textStyle.fontSize!,
                    weight: _strokeWeight(textStyle),
                    color: textStyle.color,
                  ),
          ),
          TextSpan(text: '\u202F$unitCode'),
        ],
      ),
      semanticsLabel: '$prefix$unitCode',
      style: textStyle,
    );
  }
}

/// Decorative Bitcoin Design `satoshi-v3` outline, never a BTC mark.
class KitSatoshiGlyph extends StatelessWidget {
  const KitSatoshiGlyph({
    super.key,
    required this.fontSize,
    this.weight = 500,
    this.color,
  });

  final double fontSize;
  final double weight;
  final Color? color;

  static const _heightEm = .745;
  static const _widthEm = _heightEm * 16.1 / 16.8;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size(fontSize * _widthEm, fontSize * _heightEm),
      painter: _SatoshiPainter(
        color ?? KitTheme.colorsOf(context).ink,
        1.90 + .0005 * (weight.clamp(400, 800) - 400),
      ),
    ),
  );
}

class _SatoshiPainter extends CustomPainter {
  const _SatoshiPainter(this.color, this.strokeWidth);

  final Color color;
  final double strokeWidth;

  // BitcoinDesign/Bitcoin-Icons, svg/outline/satoshi-v3.svg (MIT).
  static final _path = Path()
    ..moveTo(10.0367, 19.2593)
    ..cubicTo(11.5373, 19.6676, 13.1444, 19.5981, 14.6148, 19.0408)
    ..cubicTo(16.0852, 18.4834, 17.3497, 17.4881, 18.2149, 16.1795)
    ..cubicTo(19.0800, 14.8708, 19.5262, 13.3262, 19.4738, 11.7366)
    ..cubicTo(19.4230, 10.1936, 18.8826, 8.67536, 17.9339, 7.42903)
    ..cubicTo(16.9852, 6.18269, 15.6476, 5.26871, 14.1466, 4.80702)
    ..cubicTo(13.4394, 4.58949, 12.6957, 4.48447, 11.9616, 4.48447)
    ..cubicTo(9.52936, 4.48447, 7.87585, 5.40390, 6.59269, 6.84636)
    ..cubicTo(5.48228, 8.09462, 5.05278, 9.62876, 5.05278, 10.8106)
    ..cubicTo(5.05278, 14.2734, 8.36712, 16.5154, 11.7881, 16.5154)
    ..cubicTo(13.3155, 16.5154, 14.7357, 15.5150, 14.7357, 14.3360)
    ..cubicTo(14.7357, 11.0758, 9.10381, 12.5228, 9.10381, 9.70790)
    ..cubicTo(9.10381, 8.47444, 10.2773, 7.48567, 11.7905, 7.48567)
    ..cubicTo(13.3036, 7.48567, 14.3516, 8.38672, 14.5234, 9.17188);

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.height / 16.8)
      ..translate(-4.2, -3.6)
      ..drawPath(
        _path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = strokeWidth,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_SatoshiPainter oldDelegate) =>
      color != oldDelegate.color || strokeWidth != oldDelegate.strokeWidth;
}

/// Decorative BTC mark. For integer satoshi amounts use [KitSatoshiGlyph].
class KitBitcoinGlyph extends StatelessWidget {
  const KitBitcoinGlyph({super.key, required this.fontSize, this.color});

  final double fontSize;
  final Color? color;

  static const _widthEm = .46;

  @override
  Widget build(BuildContext context) {
    final ink = color ?? KitTheme.colorsOf(context).ink;
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size(fontSize * _widthEm, fontSize * .73),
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
