import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';
import 'package:primitives/primitives.dart';

import 'amount.dart';
import 'controls.dart';
import 'icons.dart';
import 'theme.dart';

@immutable
final class KitTotemBalance {
  const KitTotemBalance({
    required this.id,
    required this.name,
    required this.initials,
    required this.amount,
    required this.extent,
  }) : assert(extent >= -1 && extent <= 1);

  final MemberId id;
  final String name;
  final String initials;
  final KitAmount amount;

  /// Signed, normalized visual magnitude supplied by the feature.
  final double extent;
}

class KitTotemSculpture extends StatefulWidget {
  const KitTotemSculpture({
    super.key,
    required this.balances,
    required this.onExplain,
    this.emptyGroup = false,
    this.provisional = false,
    this.awaitingConfirmation = false,
    this.viewerId,
    this.personalHeadline,
    this.personalAmount,
  });

  static const stageHeight = 228.0;
  static const _horizonThickness = 2.0;
  static const _barLimit = 6;
  static double barWidthFor(int count) => switch (count) {
    <= 3 => 68,
    4 => 56,
    5 => 44,
    _ => 36,
  };

  /// Pass only the active pocket, in stable participant order.
  final List<KitTotemBalance> balances;
  final ValueChanged<MemberId> onExplain;
  final bool emptyGroup;
  final bool provisional;
  final bool awaitingConfirmation;
  final MemberId? viewerId;

  /// Optional personal balance headline shown above the sculpture.
  final String? personalHeadline;
  final KitAmount? personalAmount;

  @override
  State<KitTotemSculpture> createState() => _KitTotemSculptureState();
}

class _KitTotemSculptureState extends State<KitTotemSculpture> {
  MemberId? _active;
  bool _showOthers = false;

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final strings = KitTheme.stringsOf(context);
    final hasNonZero = widget.balances.any((item) => item.extent != 0);
    final flat = widget.emptyGroup || !hasNonZero;
    final candidates = widget.balances;
    final ranked = List.generate(candidates.length, (i) => i)
      ..sort((a, b) {
        final left = candidates[a];
        final right = candidates[b];
        if (left.id == widget.viewerId) return a == b ? 0 : -1;
        if (right.id == widget.viewerId) return 1;
        final magnitude = right.extent.abs().compareTo(left.extent.abs());
        return magnitude == 0 ? a.compareTo(b) : magnitude;
      });
    final visible = ranked.take(KitTotemSculpture._barLimit).toSet();
    final items = [
      for (final (i, item) in candidates.indexed)
        if (visible.contains(i)) item,
    ];
    final others = [
      for (final (i, item) in candidates.indexed)
        if (!visible.contains(i)) item,
    ];
    final statuses = [
      if (widget.emptyGroup) strings.nothingToSettle,
      if (widget.provisional) strings.provisionalBalances,
      if (widget.awaitingConfirmation) strings.awaitingConfirmation,
      if (flat &&
          !widget.emptyGroup &&
          !widget.provisional &&
          !widget.awaitingConfirmation)
        strings.allSettled,
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 320.0;
        final barWidth = KitTotemSculpture.barWidthFor(items.length);
        final minSlot = math.max(48.0, barWidth + (items.length <= 3 ? 28 : 8));
        final natural = math.max(minSlot * items.length, width);
        final slot = items.isEmpty
            ? width
            : math.min(
                items.length <= 3 ? 96.0 : 108.0,
                natural / items.length,
              );
        final nominal = type.style(items.length == 4 ? 13 : 16, weight: 700);
        final showAmounts =
            items.length <= 4 &&
            items.every(
              (item) =>
                  _fits(context, item.amount.plainText, nominal, slot - 4),
            );
        final activeIndex = items.indexWhere((item) => item.id == _active);
        final index = activeIndex < 0 ? 0 : activeIndex;
        return ColoredBox(
          color: type.colors.field,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.personalHeadline case final headline?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Semantics(
                    header: true,
                    child: widget.personalAmount != null
                        ? KitFormattedAmount(
                            amount: widget.personalAmount!,
                            prefix: '$headline ',
                            style: type.style(18, weight: 700),
                          )
                        : Text(
                            headline,
                            style: type.style(18, weight: 700),
                            textAlign: TextAlign.center,
                          ),
                  ),
                ),
              SizedBox(
                width: width,
                height: KitTotemSculpture.stageHeight,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      top: KitTotemSculpture.stageHeight / 2,
                      child: SizedBox(
                        key: const ValueKey('kit-zero-horizon'),
                        height: KitTotemSculpture._horizonThickness,
                        child: ColoredBox(color: type.colors.ink),
                      ),
                    ),
                    if (flat)
                      Positioned(
                        bottom: KitTotemSculpture.stageHeight / 2 + 16,
                        child: Column(
                          children: [
                            for (final status in statuses)
                              Text(status, style: type.style(18, weight: 700)),
                          ],
                        ),
                      )
                    else
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        primary: false,
                        physics: slot * items.length > width
                            ? null
                            : const NeverScrollableScrollPhysics(),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final item in items)
                              SizedBox(
                                width: slot,
                                height: KitTotemSculpture.stageHeight,
                                child: _TotemColumn(
                                  key: ValueKey(item.id),
                                  item: item,
                                  barWidth: barWidth,
                                  showAmount: showAmounts,
                                  amountStyle: nominal,
                                  onTap: () {
                                    setState(() => _active = item.id);
                                    widget.onExplain(item.id);
                                  },
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              if (!flat)
                for (final status in statuses)
                  Text(status, style: type.caption),
              if (!flat && !showAmounts)
                Row(
                  children: [
                    KitTextControl(
                      '‹',
                      label: strings.previousParticipant,
                      onTap: index > 0
                          ? () => setState(() => _active = items[index - 1].id)
                          : null,
                    ),
                    Expanded(
                      child: KitControl(
                        label: strings.participantBalanceExplainLabel(
                          items[index].name,
                          items[index].amount.spokenIn(context),
                        ),
                        onTap: () => widget.onExplain(items[index].id),
                        child: Wrap(
                          spacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            Text(items[index].name, style: type.body),
                            KitFormattedAmount(amount: items[index].amount),
                          ],
                        ),
                      ),
                    ),
                    KitTextControl(
                      '›',
                      label: strings.nextParticipant,
                      onTap: index < items.length - 1
                          ? () => setState(() => _active = items[index + 1].id)
                          : null,
                    ),
                  ],
                ),
              if (!flat && others.isNotEmpty) ...[
                KitTextControl(
                  strings.moreOthers(others.length),
                  trailing: KitChevronIcon(up: _showOthers),
                  toggled: _showOthers,
                  size: 13,
                  onTap: () => setState(() => _showOthers = !_showOthers),
                ),
                if (_showOthers)
                  for (final item in others)
                    KitControl(
                      label: strings.participantBalanceExplainLabel(
                        item.name,
                        item.amount.spokenIn(context),
                      ),
                      onTap: () => widget.onExplain(item.id),
                      child: Wrap(
                        spacing: 8,
                        alignment: WrapAlignment.center,
                        children: [
                          Text(item.name, style: type.body),
                          KitFormattedAmount(amount: item.amount),
                        ],
                      ),
                    ),
              ],
            ],
          ),
        );
      },
    );
  }

  bool _fits(
    BuildContext context,
    String label,
    TextStyle style,
    double width,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      maxLines: 1,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final fits = painter.width <= width;
    painter.dispose();
    return fits;
  }
}

class _TotemColumn extends StatelessWidget {
  const _TotemColumn({
    super.key,
    required this.item,
    required this.barWidth,
    required this.showAmount,
    required this.amountStyle,
    required this.onTap,
  });

  final KitTotemBalance item;
  final double barWidth;
  final bool showAmount;
  final TextStyle amountStyle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final strings = KitTheme.stringsOf(context);
    const horizon = KitTotemSculpture.stageHeight / 2;
    const belowHorizon = horizon + KitTotemSculpture._horizonThickness;
    return KitControl(
      label: strings.participantBalanceExplainLabel(
        item.name,
        item.amount.spokenIn(context),
      ),
      onTap: onTap,
      child: _Morph(
        value: item.extent,
        builder: (value) {
          final rise = value > 0;
          final isZero = value == 0;
          final height = isZero ? 0.0 : math.max(4.0, value.abs() * 64);
          return Stack(
            fit: StackFit.expand,
            alignment: Alignment.center,
            children: [
              if (isZero)
                Positioned(
                  top: horizon - 2,
                  height: 6,
                  width: barWidth,
                  child: _identityFace(
                    type.colors,
                    item.id,
                    Key('kit-totem-bar-${item.id}'),
                  ),
                )
              else
                Positioned(
                  top: rise ? horizon - height : belowHorizon,
                  height: height,
                  width: barWidth,
                  child: _identityFace(
                    type.colors,
                    item.id,
                    Key('kit-totem-bar-${item.id}'),
                  ),
                ),
              Positioned(
                top: rise
                    ? horizon - height - (showAmount ? 42 : 24)
                    : belowHorizon + (isZero ? 6 : height) + 4,
                left: 2,
                right: 2,
                child: Column(
                  children: [
                    Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type.style(13, weight: 700),
                    ),
                    if (showAmount)
                      KitFormattedAmount(
                        amount: item.amount,
                        style: amountStyle,
                      ),
                  ],
                ),
              ),
              if (height >= 22)
                Positioned(
                  top: rise ? horizon - 20 : belowHorizon + 2,
                  child: Text(
                    item.initials,
                    maxLines: 1,
                    style: type.style(
                      12,
                      color: KitColors.onCoral,
                      weight: 800,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

@immutable
final class KitSplitParticipant {
  const KitSplitParticipant({
    required this.id,
    required this.name,
    required this.weight,
    this.defaultWeight = 1,
  }) : assert(weight >= 0),
       assert(defaultWeight > 0);

  final MemberId id;
  final String name;
  final int weight;
  final int defaultWeight;
}

class KitParticipantTotemChip extends StatelessWidget {
  const KitParticipantTotemChip({
    super.key,
    required this.participant,
    required this.participantCount,
    required this.totalWeight,
    required this.onWeightChanged,
  });

  static double visualHeight({
    required int count,
    required int weight,
    required int totalWeight,
  }) => totalWeight <= 0 ? 0 : math.min(88, 28 * count * weight / totalWeight);

  final KitSplitParticipant participant;
  final int participantCount;
  final int totalWeight;
  final ValueChanged<int> onWeightChanged;

  @override
  Widget build(BuildContext context) {
    final included = participant.weight > 0;
    final type = KitTheme.typeOf(context);
    final strings = KitTheme.stringsOf(context);
    final height = visualHeight(
      count: participantCount,
      weight: participant.weight,
      totalWeight: totalWeight,
    );
    void increment() => onWeightChanged(participant.weight + 1);

    return SizedBox(
      width: 64,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KitControl(
            label:
                '${participant.name}, ${included ? strings.included : strings.excluded}',
            toggled: included,
            onTap: () =>
                onWeightChanged(included ? 0 : participant.defaultWeight),
            onLongPress: included ? increment : null,
            child: Column(
              children: [
                SizedBox(
                  height: 88,
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: _Morph(
                      value: height,
                      builder: (value) => SizedBox(
                        width: 30,
                        height: value.clamp(0, 88),
                        child: _identityFace(
                          type.colors,
                          participant.id,
                          Key('kit-chip-bar-${participant.id}'),
                        ),
                      ),
                    ),
                  ),
                ),
                Text(
                  participant.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: type.caption,
                ),
              ],
            ),
          ),
          KitTextControl(
            included ? '${participant.weight}×' : strings.excludedCap,
            label: strings.participantWeightLabel(
              participant.name,
              participant.weight,
            ),
            onTap: included ? increment : null,
            size: 12,
          ),
        ],
      ),
    );
  }
}

Widget _identityFace(KitColors colors, MemberId id, Key key) => CustomPaint(
  key: key,
  painter: _IdentityPainter(
    hue: colors.participantHue(id),
    pattern: colors.participantPattern(id),
    keyline: !colors.isOled,
  ),
);

class _IdentityPainter extends CustomPainter {
  const _IdentityPainter({
    required this.hue,
    required this.pattern,
    required this.keyline,
  });

  final Color hue;
  final KitEdgePattern pattern;
  final bool keyline;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final paint = Paint()
      ..color = hue
      ..isAntiAlias = false;
    canvas.drawRect(rect, paint);
    paint.color = KitColors.onCoral;
    final edge = math.min(6.0, size.width);
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, edge, size.height));
    switch (pattern) {
      case KitEdgePattern.solid:
        canvas.drawRect(Rect.fromLTWH(0, 0, edge, size.height), paint);
      case KitEdgePattern.verticalBars:
        for (var x = 1.0; x < edge; x += 3) {
          canvas.drawRect(Rect.fromLTWH(x, 0, 1, size.height), paint);
        }
      case KitEdgePattern.diagonal45 ||
          KitEdgePattern.crosshatch ||
          KitEdgePattern.chevron:
        paint.strokeWidth = 1.5;
        for (var y = -edge; y < size.height + edge; y += 5) {
          if (pattern == KitEdgePattern.chevron) {
            canvas
              ..drawLine(Offset(0, y), Offset(edge / 2, y + edge / 2), paint)
              ..drawLine(
                Offset(edge / 2, y + edge / 2),
                Offset(edge, y),
                paint,
              );
          } else {
            canvas.drawLine(Offset(0, y), Offset(edge, y - edge), paint);
            if (pattern == KitEdgePattern.crosshatch) {
              canvas.drawLine(Offset(0, y), Offset(edge, y + edge), paint);
            }
          }
        }
      case KitEdgePattern.dots ||
          KitEdgePattern.horizontalDash ||
          KitEdgePattern.checker:
        for (var y = 0.0; y < size.height; y += 6) {
          switch (pattern) {
            case KitEdgePattern.dots:
              canvas.drawCircle(Offset(edge / 2, y + 2), 1.35, paint);
            case KitEdgePattern.horizontalDash:
              canvas.drawRect(Rect.fromLTWH(0, y + 2, edge, 2), paint);
            default:
              canvas
                ..drawRect(Rect.fromLTWH(0, y, 3, 3), paint)
                ..drawRect(Rect.fromLTWH(3, y + 3, 3, 3), paint);
          }
        }
    }
    canvas.restore();
    if (keyline) {
      canvas.drawRect(
        rect.deflate(.75),
        paint
          ..color = const Color(0xFF121210)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(_IdentityPainter oldDelegate) =>
      oldDelegate.hue != hue ||
      oldDelegate.pattern != pattern ||
      oldDelegate.keyline != keyline;
}

class _Morph extends StatefulWidget {
  const _Morph({required this.value, required this.builder});
  final double value;
  final Widget Function(double) builder;

  @override
  State<_Morph> createState() => _MorphState();
}

class _MorphState extends State<_Morph> with SingleTickerProviderStateMixin {
  late final _animation = AnimationController.unbounded(
    vsync: this,
    value: widget.value,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (KitMotion.reduced(context)) _animation.value = widget.value;
  }

  @override
  void didUpdateWidget(_Morph oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value == oldWidget.value) return;
    if (KitMotion.reduced(context)) {
      _animation.value = widget.value;
    } else {
      _animation.animateWith(
        SpringSimulation(
          KitMotion.totemSpring,
          _animation.value,
          widget.value,
          _animation.velocity,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _animation,
    builder: (_, _) => widget.builder(_animation.value),
  );

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }
}
