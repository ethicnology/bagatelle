import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:primitives/primitives.dart';

import 'strings.dart';

enum KitBrightness { oled, paper }

class KitSystemBars extends StatelessWidget {
  const KitSystemBars({
    super.key,
    this.brightness = KitBrightness.oled,
    required this.child,
  });

  final KitBrightness brightness;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final oled = brightness == KitBrightness.oled;
    final icons = oled ? Brightness.light : Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: const Color(0x00000000),
        statusBarBrightness: oled ? Brightness.dark : Brightness.light,
        statusBarIconBrightness: icons,
        systemNavigationBarColor: KitColors(brightness).field,
        systemNavigationBarIconBrightness: icons,
      ),
      child: child,
    );
  }
}

enum KitEdgePattern {
  verticalBars,
  diagonal45,
  dots,
  crosshatch,
  horizontalDash,
  checker,
  chevron,
  solid,
}

final class KitColors {
  const KitColors(this.brightness);

  final KitBrightness brightness;
  bool get isOled => brightness == KitBrightness.oled;
  Color get field => isOled ? const Color(0xFF000000) : const Color(0xFFF4F1E8);
  Color get ink => isOled ? const Color(0xFFEFECE4) : const Color(0xFF121210);
  Color get secondary =>
      isOled ? const Color(0xFFA8A29A) : const Color(0xFF575248);
  Color get hairline =>
      isOled ? const Color(0xFF6B6558) : const Color(0xFF8A8372);
  Color get proven =>
      isOled ? const Color(0xFF9BE870) : const Color(0xFF14532D);
  static const coral = Color(0xFFFF6B35);
  static const onCoral = Color(0xFF000000);
  // Keep the exact reference hues in both themes. The black structural
  // keyline, not the fill, provides contrast against the Paper field.
  static const participantHues = [
    Color(0xFFC5E803),
    Color(0xFFFFD500),
    coral,
    Color(0xFF4DA3FF),
    Color(0xFFFF8FB8),
    Color(0xFFB79CFF),
    Color(0xFF35D0BA),
    Color(0xFFC99A5B),
  ];

  Color participantHue(MemberId id) => participantHues[id.hueSlot];
  KitEdgePattern participantPattern(MemberId id) =>
      KitEdgePattern.values[id.patternSlot];
}

final class KitTypography {
  const KitTypography(this.colors);
  final KitColors colors;

  TextStyle style(
    double size, {
    double? lineHeight,
    double weight = 400,
    Color? color,
    double? letterSpacing,
  }) => TextStyle(
    fontFamily: 'GolosText',
    fontFamilyFallback: const ['NotoSansArmenian'],
    package: 'kit',
    fontSize: size,
    height: lineHeight == null ? null : lineHeight / size,
    fontVariations: [
      FontVariation(
        'wght',
        weight.clamp(colors.isOled ? 500 : 400, 800).toDouble(),
      ),
    ],
    fontFeatures: const [FontFeature.tabularFigures()],
    color: color ?? colors.ink,
    letterSpacing: letterSpacing,
  );

  TextStyle get body => style(16);
  TextStyle get caption => style(12, color: colors.secondary);
  TextStyle get amountHero =>
      style(64, lineHeight: 68, weight: 700, letterSpacing: -2);
  TextStyle get amountBalanceHero =>
      style(44, weight: 700, letterSpacing: -1.4);
  TextStyle get amountLarge => style(38, lineHeight: 42, weight: 700);
  TextStyle get amountMedium => style(22, lineHeight: 26, weight: 700);
}

abstract final class KitMotion {
  static const pressDuration = Duration(milliseconds: 70);
  static const sheetDuration = Duration(milliseconds: 260);
  static const pressSpring = SpringDescription(
    mass: 1,
    stiffness: 520,
    damping: 38,
  );
  static const totemSpring = SpringDescription(
    mass: 1,
    stiffness: 420,
    damping: 26,
  );

  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;
}

class KitTheme extends InheritedWidget {
  const KitTheme({
    super.key,
    this.brightness = KitBrightness.oled,
    this.bitcoinUnit = BitcoinUnit.sats,
    this.strings = const KitStrings.fr(),
    required super.child,
  });

  final KitBrightness brightness;
  final BitcoinUnit bitcoinUnit;
  final KitStrings strings;
  static KitColors colorsOf(BuildContext context) => KitColors(
    context.dependOnInheritedWidgetOfExactType<KitTheme>()?.brightness ??
        KitBrightness.oled,
  );
  static BitcoinUnit bitcoinUnitOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<KitTheme>()?.bitcoinUnit ??
      BitcoinUnit.sats;
  static KitStrings stringsOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<KitTheme>()?.strings ??
      const KitStrings.fr();
  static KitTypography typeOf(BuildContext context) =>
      KitTypography(colorsOf(context));

  @override
  bool updateShouldNotify(KitTheme oldWidget) =>
      brightness != oldWidget.brightness ||
      bitcoinUnit != oldWidget.bitcoinUnit ||
      strings != oldWidget.strings;
}
