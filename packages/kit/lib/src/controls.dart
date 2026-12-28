import 'dart:async';

import 'package:flutter/semantics.dart' show SemanticsRole;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' as material;

import 'amount.dart';
import 'icons.dart';
import 'theme.dart';

/// Shared minimum hit area, keyboard activation, and physical press joint.
class KitControl extends StatefulWidget {
  const KitControl({
    super.key,
    required this.label,
    required this.onTap,
    required this.child,
    this.onLongPress,
    this.role,
    this.selected,
    this.toggled,
    this.primary = false,
    this.busy = false,
    this.alignment = Alignment.center,
    this.padding = EdgeInsets.zero,
  });

  final String label;
  final FutureOr<void> Function()? onTap;
  final VoidCallback? onLongPress;
  final Widget child;
  final SemanticsRole? role;
  final bool? selected;
  final bool? toggled;
  final bool primary;
  final bool busy;
  final Alignment alignment;
  final EdgeInsets padding;

  @override
  State<KitControl> createState() => _KitControlState();
}

class _KitControlState extends State<KitControl> {
  bool _focus = false;
  bool _pressed = false;
  bool _hapticPlayed = false;
  bool _pending = false;
  bool _showPending = false;
  Timer? _release;
  Timer? _pendingDelay;

  bool get _busy => widget.busy || _showPending;
  bool get _enabled => widget.onTap != null && !widget.busy && !_pending;

  @override
  void dispose() {
    _release?.cancel();
    _pendingDelay?.cancel();
    super.dispose();
  }

  void _paintPress() {
    _release?.cancel();
    if (!_pressed) setState(() => _pressed = true);
  }

  void _haptic() {
    if (_hapticPlayed) return;
    _hapticPlayed = true;
    unawaited(HapticFeedback.lightImpact());
  }

  void _cancelPress() {
    _release?.cancel();
    _hapticPlayed = false;
    if (_pressed) setState(() => _pressed = false);
  }

  void _releaseSoon() {
    _release?.cancel();
    _release = Timer(const Duration(milliseconds: 85), _cancelPress);
  }

  void _activate() {
    if (!_enabled) return;
    _paintPress();
    _haptic();
    _releaseSoon();
    final result = widget.onTap!();
    if (result case final Future<void> pending) {
      setState(() => _pending = true);
      _pendingDelay = Timer(const Duration(milliseconds: 100), () {
        setState(() => _showPending = true);
      });
      unawaited(
        pending.whenComplete(() {
          _pendingDelay?.cancel();
          if (mounted) {
            setState(() {
              _pending = false;
              _showPending = false;
            });
          }
        }),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = KitTheme.colorsOf(context);
    final strings = KitTheme.stringsOf(context);
    final enabled = _enabled;
    final filled = widget.primary && (widget.onTap != null || _busy);
    final disabledPrimary = widget.primary && !filled;
    final highContrast = MediaQuery.maybeOf(context)?.highContrast ?? false;
    return Semantics(
      container: true,
      button: widget.role == null,
      role: widget.role,
      enabled: enabled,
      selected: widget.selected,
      toggled: widget.toggled,
      label: widget.label,
      liveRegion: _busy,
      value: _busy ? strings.busyValue : null,
      onTap: enabled ? _activate : null,
      onLongPress: enabled ? widget.onLongPress : null,
      child: FocusableActionDetector(
        enabled: enabled,
        onShowFocusHighlight: (focus) => setState(() => _focus = focus),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _activate();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: enabled ? _activate : null,
          onTapDown: enabled ? (_) => _haptic() : null,
          onTapCancel: enabled ? _cancelPress : null,
          onLongPress: enabled ? widget.onLongPress : null,
          child: Listener(
            onPointerDown: enabled
                ? (_) {
                    _hapticPlayed = false;
                    _paintPress();
                  }
                : null,
            onPointerUp: enabled ? (_) => _releaseSoon() : null,
            onPointerCancel: enabled ? (_) => _cancelPress() : null,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              child: CustomPaint(
                foregroundPainter: _focus ? _FocusPainter(colors) : null,
                child: Transform.scale(
                  scale: _pressed && !KitMotion.reduced(context) ? .98 : 1,
                  transformHitTests: false,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: _pressed
                          ? Color.lerp(
                              colors.field,
                              colors.ink,
                              filled ? .76 : .22,
                            )
                          : filled
                          ? colors.ink
                          : disabledPrimary
                          ? colors.ink.withValues(alpha: .09)
                          : null,
                      border: _pressed || highContrast
                          ? Border.all(
                              color: _pressed && filled
                                  ? colors.field
                                  : colors.ink,
                              width: _pressed ? 2 : 1,
                            )
                          : null,
                    ),
                    child: Align(
                      alignment: widget.alignment,
                      widthFactor: 1,
                      heightFactor: 1,
                      child: Padding(
                        padding: widget.padding,
                        child: ExcludeSemantics(
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Opacity(
                                opacity: _busy ? 0 : 1,
                                child: widget.child,
                              ),
                              if (_busy)
                                KitActivity(
                                  color: filled ? colors.field : colors.ink,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class KitActivity extends StatelessWidget {
  const KitActivity({super.key, this.color});

  final Color? color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 18,
    child: material.CircularProgressIndicator(
      strokeWidth: 2,
      color: color ?? KitTheme.colorsOf(context).ink,
    ),
  );
}

class _FocusPainter extends CustomPainter {
  const _FocusPainter(this.colors);
  final KitColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()..style = PaintingStyle.stroke;
    canvas
      ..drawRect(
        rect.deflate(1.5),
        paint
          ..strokeWidth = 3
          ..color = colors.ink,
      )
      ..drawRect(
        rect.deflate(4),
        paint
          ..strokeWidth = 2
          ..color = colors.field,
      );
  }

  @override
  bool shouldRepaint(_FocusPainter oldDelegate) =>
      oldDelegate.colors.brightness != colors.brightness;
}

class KitTextControl extends StatelessWidget {
  const KitTextControl(
    this.text, {
    super.key,
    required this.onTap,
    this.label,
    this.primary = false,
    this.busy = false,
    this.selected,
    this.toggled,
    this.role,
    this.size = 15,
    this.alignment = Alignment.center,
    this.leading,
    this.trailing,
    this.pocket,
    this.amount,
    this.amountSuffix,
    this.padding,
    this.secondary = false,
    this.fitSingleLine = false,
    this.weight,
    this.trailingAtEnd = false,
  });

  final String text;
  final FutureOr<void> Function()? onTap;
  final String? label;
  final bool primary;
  final bool busy;
  final bool? selected;
  final bool? toggled;
  final SemanticsRole? role;
  final double size;
  final Alignment alignment;
  final Widget? leading;
  final Widget? trailing;
  final KitPocket? pocket;
  final KitAmount? amount;
  final String? amountSuffix;
  final EdgeInsets? padding;
  final bool secondary;
  final bool fitSingleLine;
  final double? weight;
  final bool trailingAtEnd;

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final style = type
        .style(
          size,
          weight: weight ?? (selected == true || primary ? 700 : 500),
          color: switch ((primary, onTap != null, selected)) {
            (true, true, _) => type.colors.field,
            (_, false, _) || (_, _, false) => type.colors.secondary,
            _ => type.colors.ink,
          },
        )
        .copyWith(
          decoration: selected == true ? TextDecoration.underline : null,
        );
    final title = switch ((pocket, amount)) {
      (final value?, _) => KitPocketLabel(value, prefix: text, style: style),
      (_, final value?) => KitFormattedAmount(
        amount: value,
        prefix: text,
        suffix: amountSuffix,
        style: style,
      ),
      _ when fitSingleLine => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: alignment,
        child: Text(text, maxLines: 1, softWrap: false, style: style),
      ),
      _ => Text(
        text,
        style: style,
        textAlign: alignment == Alignment.center
            ? TextAlign.center
            : TextAlign.start,
      ),
    };
    final control = KitControl(
      label:
          label ??
          '$text${pocket?.displayLabel ?? ''}${amount?.spokenIn(context) ?? ''}${amountSuffix ?? ''}',
      onTap: onTap,
      primary: primary,
      busy: busy,
      selected: selected,
      toggled: toggled,
      role: role,
      alignment: alignment,
      padding:
          padding ??
          EdgeInsets.symmetric(
            horizontal: 8,
            vertical: primary || secondary ? 12 : 0,
          ),
      child: leading == null && trailing == null
          ? title
          : Row(
              mainAxisSize: trailingAtEnd ? MainAxisSize.max : MainAxisSize.min,
              children: [
                if (leading case final icon?) ...[
                  icon,
                  const SizedBox(width: 8),
                ],
                Flexible(
                  fit: trailingAtEnd ? FlexFit.tight : FlexFit.loose,
                  child: title,
                ),
                if (trailing case final icon?) ...[
                  const SizedBox(width: 4),
                  icon,
                ],
              ],
            ),
    );
    return secondary
        ? ColoredBox(
            color: type.colors.ink.withValues(alpha: .09),
            child: control,
          )
        : control;
  }
}

/// A compact, wrapping disclosure for a status with optional context.
class KitStatusLine extends StatefulWidget {
  const KitStatusLine(this.label, {super.key, required this.detail});

  final String label;
  final String detail;

  @override
  State<KitStatusLine> createState() => _KitStatusLineState();
}

class KitDisclosureControl extends StatelessWidget {
  const KitDisclosureControl(
    this.label, {
    super.key,
    required this.expanded,
    required this.onTap,
  });

  final String label;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => KitTextControl(
    label,
    onTap: onTap,
    toggled: expanded,
    size: 13,
    alignment: Alignment.centerLeft,
    padding: EdgeInsets.zero,
    trailing: KitChevronIcon(up: expanded),
  );
}

class KitSummaryRow extends StatelessWidget {
  const KitSummaryRow({
    super.key,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.value,
    this.spokenValue,
    this.leading,
    this.selected = false,
  }) : _textValue = null,
       hint = null,
       liveRegion = false;

  const KitSummaryRow.labelValue({
    super.key,
    required this.title,
    required String value,
    this.onTap,
    this.hint,
    this.liveRegion = false,
  }) : _textValue = value,
       spokenValue = value,
       value = null,
       subtitle = null,
       leading = null,
       selected = false;

  final String title;
  final VoidCallback? onTap;
  final String? subtitle;
  final Widget? value;
  final String? _textValue;
  final String? spokenValue;
  final Widget? leading;
  final bool selected;
  final String? hint;
  final bool liveRegion;

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    const padding = EdgeInsets.symmetric(vertical: 8);
    final label = [title, ?subtitle, ?spokenValue].join('. ');
    if (_textValue case final detail?) {
      final textScaler = MediaQuery.textScalerOf(context);
      final direction = Directionality.of(context);
      final labelStyle = type.style(16, weight: 700);
      double width(String text, TextStyle style) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: direction,
          textScaler: textScaler,
        )..layout();
        final measured = painter.width;
        painter.dispose();
        return measured;
      }

      final fields = LayoutBuilder(
        builder: (_, bounds) {
          final titleText = Text(title, style: labelStyle);
          final valueText = Text(detail, style: type.caption);
          return width(title, labelStyle) + 12 + width(detail, type.caption) <=
                  bounds.maxWidth
              ? Row(children: [titleText, const Spacer(), valueText])
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [titleText, const SizedBox(height: 4), valueText],
                );
        },
      );
      if (onTap == null) {
        return Semantics(
          label: label,
          hint: hint,
          liveRegion: liveRegion,
          excludeSemantics: true,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: padding,
              child: Align(alignment: Alignment.centerLeft, child: fields),
            ),
          ),
        );
      }
      return KitControl(
        label: label,
        onTap: onTap,
        padding: padding,
        child: Row(
          children: [
            Expanded(child: fields),
            const SizedBox(width: 8),
            const KitNextIcon(),
          ],
        ),
      );
    }
    final stack = MediaQuery.textScalerOf(context).scale(15) > 19.5;
    return KitControl(
      label: label,
      selected: selected,
      onTap: onTap,
      padding: padding,
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 8)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: type.style(16, weight: 700)),
                if (subtitle != null) Text(subtitle!, style: type.caption),
                if (stack && value != null) value!,
              ],
            ),
          ),
          if (!stack && value != null) ...[
            const SizedBox(width: 8),
            Flexible(
              child: Align(alignment: Alignment.centerRight, child: value!),
            ),
          ],
          const SizedBox(width: 8),
          if (selected) const KitCheckIcon() else const KitNextIcon(),
        ],
      ),
    );
  }
}

class KitRadioChoice extends StatelessWidget {
  const KitRadioChoice(
    this.label, {
    super.key,
    required this.checked,
    required this.onTap,
  });

  final String label;
  final bool checked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    return MergeSemantics(
      child: Semantics(
        checked: checked,
        inMutuallyExclusiveGroup: true,
        child: KitControl(
          label: label,
          onTap: onTap,
          child: Row(
            children: [
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: type.colors.ink),
                ),
                alignment: Alignment.center,
                child: checked
                    ? Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: type.colors.ink,
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: type.style(15, weight: checked ? 700 : 500),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KitStatusLineState extends State<KitStatusLine> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      KitDisclosureControl(
        widget.label,
        expanded: _expanded,
        onTap: () => setState(() => _expanded = !_expanded),
      ),
      if (_expanded)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(widget.detail, style: KitTheme.typeOf(context).caption),
        ),
    ],
  );
}

class KitSheetHeader extends StatefulWidget {
  const KitSheetHeader({
    super.key,
    required this.onDismiss,
    this.onBack,
    this.title,
    this.contents,
    this.grabberWidth = 36,
  });

  final VoidCallback onDismiss;
  final VoidCallback? onBack;
  final String? title;
  final Widget? contents;
  final double grabberWidth;

  @override
  State<KitSheetHeader> createState() => _KitSheetHeaderState();
}

class _KitSheetHeaderState extends State<KitSheetHeader> {
  double _drag = 0;

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final strings = KitTheme.stringsOf(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onVerticalDragStart: (_) => _drag = 0,
      onVerticalDragUpdate: (event) => _drag += event.primaryDelta ?? 0,
      onVerticalDragEnd: (event) {
        if (_drag > 48 || (event.primaryVelocity ?? 0) > 450) {
          widget.onDismiss();
        }
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 2),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: type.colors.hairline,
                borderRadius: const BorderRadius.all(Radius.circular(2)),
              ),
              child: SizedBox(width: widget.grabberWidth, height: 4),
            ),
          ),
          Row(
            children: [
              KitTextControl(
                widget.onBack == null ? '×' : '‹',
                label: widget.onBack == null ? strings.close : strings.back,
                size: 26,
                onTap: widget.onBack ?? widget.onDismiss,
              ),
              Expanded(
                child:
                    widget.contents ??
                    Semantics(
                      header: true,
                      child: Text(
                        widget.title ?? '',
                        style: type.style(16, weight: 700),
                      ),
                    ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class KitTextInput extends StatefulWidget {
  const KitTextInput({
    super.key,
    required this.controller,
    required this.label,
    this.placeholder,
    this.onChanged,
    this.onSubmitted,
    this.keyboardType,
    this.focusNode,
    this.autofocus = false,
    this.outlined = false,
    this.privateEntry = false,
    this.height = 48,
    this.textStyle,
  });

  final TextEditingController controller;
  final String label;
  final String? placeholder;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputType? keyboardType;
  final FocusNode? focusNode;
  final bool autofocus;
  final bool outlined;
  final bool privateEntry;
  final double height;
  final TextStyle? textStyle;

  @override
  State<KitTextInput> createState() => _KitTextInputState();
}

class _KitTextInputState extends State<KitTextInput> {
  late final _ownFocus = FocusNode();
  FocusNode get _focus => widget.focusNode ?? _ownFocus;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_updateFocus);
  }

  void _updateFocus() => setState(() {});

  @override
  void didUpdateWidget(KitTextInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? _ownFocus).removeListener(_updateFocus);
      _focus.addListener(_updateFocus);
    }
  }

  @override
  void dispose() {
    _focus.removeListener(_updateFocus);
    _ownFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final materialDelegates =
        Localizations.of<material.MaterialLocalizations>(
              context,
              material.MaterialLocalizations,
            ) ==
            null
        ? const [material.DefaultMaterialLocalizations.delegate]
        : const <LocalizationsDelegate<dynamic>>[];
    return Semantics(
      label: widget.label,
      child: SizedBox(
        height: widget.height,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            border: widget.outlined && !_focus.hasFocus
                ? Border.all(color: type.colors.hairline)
                : null,
          ),
          child: CustomPaint(
            foregroundPainter: _focus.hasFocus
                ? _FocusPainter(type.colors)
                : null,
            child: Localizations.override(
              context: context,
              locale: materialDelegates.isNotEmpty ? const Locale('en') : null,
              delegates: materialDelegates,
              child: material.Material(
                type: material.MaterialType.transparency,
                child: ListenableBuilder(
                  listenable: widget.controller,
                  builder: (context, child) => Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      if (widget.controller.text.isEmpty)
                        IgnorePointer(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: ExcludeSemantics(
                              child: Text(
                                widget.placeholder ?? widget.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: type.style(
                                  15,
                                  color: type.colors.secondary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      child!,
                    ],
                  ),
                  child: material.TextField(
                    controller: widget.controller,
                    focusNode: _focus,
                    autofocus: widget.autofocus,
                    autocorrect: !widget.privateEntry,
                    enableSuggestions: !widget.privateEntry,
                    enableIMEPersonalizedLearning: !widget.privateEntry,
                    style: widget.textStyle ?? type.style(15),
                    cursorColor: type.colors.ink,
                    keyboardType: widget.keyboardType,
                    onChanged: widget.onChanged,
                    onSubmitted: widget.onSubmitted,
                    textAlignVertical: TextAlignVertical.center,
                    contextMenuBuilder: (menuContext, editable) {
                      if (SystemContextMenu.isSupportedByField(editable)) {
                        return SystemContextMenu.editableText(
                          editableTextState: editable,
                        );
                      }
                      return Localizations.override(
                        context: context,
                        locale: materialDelegates.isNotEmpty
                            ? const Locale('en')
                            : null,
                        delegates: materialDelegates,
                        child:
                            material.AdaptiveTextSelectionToolbar.editableText(
                              editableTextState: editable,
                            ),
                      );
                    },
                    decoration: const material.InputDecoration(
                      border: material.InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 14,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Non-shifting overlay toast that never pushes interactive controls down.
class KitFloatingToast extends StatelessWidget {
  const KitFloatingToast({
    super.key,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.onDismiss,
  });

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    return IgnorePointer(
      ignoring: onAction == null && onDismiss == null,
      child: SafeArea(
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 72),
            child: Semantics(
              liveRegion: true,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: type.colors.field,
                  border: Border.all(color: type.colors.ink, width: 1.5),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          message,
                          style: type.style(14, weight: 600),
                        ),
                      ),
                      if (actionLabel != null && onAction != null) ...[
                        const SizedBox(width: 8),
                        KitTextControl(actionLabel!, size: 13, onTap: onAction),
                      ],
                      if (onDismiss != null)
                        KitTextControl(
                          '×',
                          label: KitTheme.stringsOf(context)
                              .dismissNotification,
                          size: 18,
                          onTap: onDismiss,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
