import 'package:flutter/widgets.dart';

import 'theme.dart';

class KitChevronIcon extends StatelessWidget {
  const KitChevronIcon({super.key, this.up = false});

  final bool up;

  @override
  Widget build(BuildContext context) =>
      _icon(context, up ? _Mark.chevronUp : _Mark.chevronDown);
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

enum _Mark { chevronUp, chevronDown, backspace, check, box, boxChecked }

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
    final path = Path();
    switch (mark) {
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
