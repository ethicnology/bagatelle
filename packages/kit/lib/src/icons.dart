import 'package:flutter/widgets.dart';

import 'controls.dart';
import 'theme.dart';

class KitChevronIcon extends StatelessWidget {
  const KitChevronIcon({super.key, this.up = false});

  final bool up;

  @override
  Widget build(BuildContext context) =>
      _icon(context, up ? _Mark.chevronUp : _Mark.chevronDown);
}

class KitNextIcon extends StatelessWidget {
  const KitNextIcon({super.key});

  @override
  Widget build(BuildContext context) => RotatedBox(
    quarterTurns: Directionality.of(context) == TextDirection.ltr ? 3 : 1,
    child: const KitChevronIcon(),
  );
}

class KitSearchIcon extends StatelessWidget {
  const KitSearchIcon({super.key});

  @override
  Widget build(BuildContext context) => _icon(context, _Mark.search, 20);
}

class KitMoreIcon extends StatelessWidget {
  const KitMoreIcon({super.key});

  @override
  Widget build(BuildContext context) => _icon(context, _Mark.more, 20);
}

class KitBackspaceIcon extends StatelessWidget {
  const KitBackspaceIcon({super.key});

  @override
  Widget build(BuildContext context) => _icon(context, _Mark.backspace, 24);
}

class KitCheckIcon extends StatelessWidget {
  const KitCheckIcon({
    super.key,
    this.color,
    this.boxed = false,
    this.checked = true,
  });

  final Color? color;
  final bool boxed;
  final bool checked;

  @override
  Widget build(BuildContext context) => _icon(
    context,
    boxed ? (checked ? _Mark.boxChecked : _Mark.box) : _Mark.check,
    16,
    color,
  );
}

enum _Mark {
  chevronUp,
  chevronDown,
  backspace,
  check,
  box,
  boxChecked,
  search,
  more,
}

Widget _icon(
  BuildContext context,
  _Mark mark, [
  double size = 14,
  Color? color,
]) => ExcludeSemantics(
  child: CustomPaint(
    size: Size.square(size),
    painter: _MarkPainter(mark, color ?? KitTheme.colorsOf(context).ink),
  ),
);

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.mark, this.color);
  final _Mark mark;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.width / 2;
    if (mark == _Mark.more) {
      final paint = Paint()..color = color;
      for (final offset in [-6.0, 0.0, 6.0]) {
        canvas.drawCircle(Offset(c + offset, c), 1.5, paint);
      }
      return;
    }
    final path = Path();
    switch (mark) {
      case _Mark.more:
        return;
      case _Mark.search:
        path
          ..addOval(Rect.fromCircle(center: Offset(c - 2, c - 2), radius: 5.5))
          ..moveTo(c + 2, c + 2)
          ..lineTo(c + 8, c + 8);
      case _Mark.chevronUp:
      case _Mark.chevronDown:
        final d = mark == _Mark.chevronUp ? -1 : 1;
        path
          ..moveTo(c - 4, c - 2 * d)
          ..lineTo(c, c + 2 * d)
          ..lineTo(c + 4, c - 2 * d);
      case _Mark.backspace:
        path
          ..moveTo(2, c)
          ..lineTo(8, c - 6)
          ..lineTo(22, c - 6)
          ..lineTo(22, c + 6)
          ..lineTo(8, c + 6)
          ..close()
          ..moveTo(12, c - 2.5)
          ..lineTo(17, c + 2.5)
          ..moveTo(17, c - 2.5)
          ..lineTo(12, c + 2.5);
      case _Mark.box:
      case _Mark.boxChecked:
      case _Mark.check:
        if (mark != _Mark.check) {
          path.addRect(Rect.fromLTRB(1, 1, size.width - 1, size.height - 1));
        }
        if (mark != _Mark.box) {
          path
            ..moveTo(c - 4, c)
            ..lineTo(c - 1.5, c + 2.5)
            ..lineTo(c + 4, c - 3);
        }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeJoin = StrokeJoin.bevel,
    );
  }

  @override
  bool shouldRepaint(_MarkPainter oldDelegate) =>
      oldDelegate.mark != mark || oldDelegate.color != color;
}

/// Bauhaus monochrome expense categories matching Tricount.
enum KitCategoryKind {
  general('Général'),
  food('Resto / Bar'),
  groceries('Courses'),
  lodging('Logement'),
  transport('Transport'),
  activity('Activité'),
  shopping('Achats'),
  entertainment('Sorties');

  const KitCategoryKind(this.label);
  final String label;

  static KitCategoryKind? tryParse(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final lower = raw.trim().toLowerCase();
    for (final kind in values) {
      if (kind.name == lower || kind.label.toLowerCase() == lower) {
        return kind;
      }
    }
    return null;
  }
}

/// Crisp 1.5dp monochrome Bauhaus geometric vector icon for [KitCategoryKind].
class KitCategoryIcon extends StatelessWidget {
  const KitCategoryIcon({
    super.key,
    required this.category,
    this.size = 18,
    this.color,
  });

  final KitCategoryKind category;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size.square(size),
      painter: _CategoryPainter(
        category,
        color ?? KitTheme.colorsOf(context).ink,
      ),
    ),
  );
}

class _CategoryPainter extends CustomPainter {
  const _CategoryPainter(this.category, this.color);

  final KitCategoryKind category;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / 20, size.height / 20);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeJoin = StrokeJoin.bevel
      ..strokeCap = StrokeCap.square;
    final path = Path();
    switch (category) {
      case KitCategoryKind.general:
        path
          ..addRect(const Rect.fromLTWH(2.5, 2.5, 6, 6))
          ..addRect(const Rect.fromLTWH(11.5, 2.5, 6, 6))
          ..addRect(const Rect.fromLTWH(2.5, 11.5, 6, 6))
          ..addRect(const Rect.fromLTWH(11.5, 11.5, 6, 6));
      case KitCategoryKind.food:
        // Geometric fork & knife
        path
          ..moveTo(5, 2.5)
          ..lineTo(5, 9)
          ..moveTo(8, 2.5)
          ..lineTo(8, 9)
          ..moveTo(5, 9)
          ..lineTo(8, 9)
          ..moveTo(6.5, 9)
          ..lineTo(6.5, 17.5)
          ..moveTo(14.5, 2.5)
          ..lineTo(14.5, 17.5)
          ..moveTo(14.5, 2.5)
          ..lineTo(12, 6)
          ..lineTo(12, 10)
          ..lineTo(14.5, 10);
      case KitCategoryKind.groceries:
        // Geometric basket
        path
          ..moveTo(2.5, 8)
          ..lineTo(17.5, 8)
          ..lineTo(15.5, 16.5)
          ..lineTo(4.5, 16.5)
          ..close()
          ..moveTo(6.5, 8)
          ..lineTo(9, 3.5)
          ..moveTo(13.5, 8)
          ..lineTo(11, 3.5);
      case KitCategoryKind.lodging:
        // Bauhaus house
        path
          ..moveTo(2.5, 9.5)
          ..lineTo(10, 3)
          ..lineTo(17.5, 9.5)
          ..moveTo(4.5, 8.5)
          ..lineTo(4.5, 17)
          ..lineTo(15.5, 17)
          ..lineTo(15.5, 8.5)
          ..addRect(const Rect.fromLTWH(8.5, 12, 3, 5));
      case KitCategoryKind.transport:
        // Geometric vehicle
        path
          ..moveTo(3, 10)
          ..lineTo(5.5, 5)
          ..lineTo(14.5, 5)
          ..lineTo(17, 10)
          ..lineTo(17.5, 10)
          ..lineTo(17.5, 14)
          ..lineTo(2.5, 14)
          ..lineTo(2.5, 10)
          ..close();
        canvas
          ..drawCircle(const Offset(6, 15.5), 1.6, paint)
          ..drawCircle(const Offset(14, 15.5), 1.6, paint);
      case KitCategoryKind.activity:
        // Mountain peaks + sun
        path
          ..moveTo(2, 16.5)
          ..lineTo(8, 6.5)
          ..lineTo(12.5, 13.5)
          ..lineTo(14.5, 10.5)
          ..lineTo(18, 16.5)
          ..close();
        canvas.drawCircle(const Offset(14.5, 5), 1.8, paint);
      case KitCategoryKind.shopping:
        // Price tag
        path
          ..moveTo(3, 10)
          ..lineTo(10, 3)
          ..lineTo(17, 3)
          ..lineTo(17, 10)
          ..lineTo(10, 17)
          ..close();
        canvas.drawCircle(const Offset(13.5, 6.5), 1.3, paint);
      case KitCategoryKind.entertainment:
        // Geometric ticket
        path
          ..moveTo(2.5, 5.5)
          ..lineTo(17.5, 5.5)
          ..lineTo(17.5, 8.5)
          ..lineTo(15.5, 10)
          ..lineTo(17.5, 11.5)
          ..lineTo(17.5, 14.5)
          ..lineTo(2.5, 14.5)
          ..lineTo(2.5, 11.5)
          ..lineTo(4.5, 10)
          ..lineTo(2.5, 8.5)
          ..close()
          ..moveTo(10, 7.5)
          ..lineTo(10, 12.5);
    }
    canvas
      ..drawPath(path, paint)
      ..restore();
  }

  @override
  bool shouldRepaint(_CategoryPainter oldDelegate) =>
      oldDelegate.category != category || oldDelegate.color != color;
}

/// Compact horizontal category selector strip.
class KitCategoryStrip extends StatelessWidget {
  const KitCategoryStrip({
    super.key,
    required this.selected,
    required this.onSelected,
    this.showAll = false,
    this.onClear,
  });

  final KitCategoryKind? selected;
  final ValueChanged<KitCategoryKind> onSelected;
  final bool showAll;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final strings = KitTheme.stringsOf(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          if (showAll && onClear != null)
            KitTextControl(
              strings.allCategories,
              selected: selected == null,
              size: 13,
              onTap: onClear,
            ),
          for (final kind in KitCategoryKind.values)
            KitControl(
              label: strings.categoryLabel(kind),
              selected: selected == kind,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              onTap: () => onSelected(kind),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      width: 2,
                      color: selected == kind
                          ? type.colors.ink
                          : type.colors.field,
                    ),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      KitCategoryIcon(
                        category: kind,
                        size: 16,
                        color: selected == kind
                            ? type.colors.ink
                            : type.colors.secondary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        strings.categoryLabel(kind),
                        style: type.style(
                          13,
                          weight: selected == kind ? 700 : 500,
                          color: selected == kind
                              ? type.colors.ink
                              : type.colors.secondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
