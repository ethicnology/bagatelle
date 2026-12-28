import 'package:flutter/widgets.dart';

import 'controls.dart';
import 'icons.dart';
import 'strings.dart';
import 'theme.dart';

/// Bauhaus month-grid date picker clamping selection to `<= today`.
class KitCalendarPickerSheet extends StatefulWidget {
  const KitCalendarPickerSheet({
    super.key,
    required this.initialDate,
    required this.today,
    required this.onSelect,
    required this.onDismiss,
    this.title,
    this.onBack,
  });

  final DateTime initialDate;
  final DateTime today;
  final ValueChanged<DateTime> onSelect;
  final VoidCallback onDismiss;
  final String? title;
  final VoidCallback? onBack;

  @override
  State<KitCalendarPickerSheet> createState() => _KitCalendarPickerSheetState();
}

class _KitCalendarPickerSheetState extends State<KitCalendarPickerSheet> {
  late DateTime _todayDay;
  late DateTime _selectedDay;
  late DateTime _displayedMonth;

  @override
  void initState() {
    super.initState();
    _todayDay = _dateOnly(widget.today);
    final initial = _dateOnly(widget.initialDate);
    _selectedDay = initial.isAfter(_todayDay) ? _todayDay : initial;
    _displayedMonth = DateTime(_selectedDay.year, _selectedDay.month);
  }

  static DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  bool get _canGoNextMonth =>
      _displayedMonth.year < _todayDay.year ||
      (_displayedMonth.year == _todayDay.year &&
          _displayedMonth.month < _todayDay.month);

  bool get _canGoPrevMonth =>
      _displayedMonth.year > 1971 ||
      (_displayedMonth.year == 1971 && _displayedMonth.month > 1);

  void _previousMonth() {
    if (!_canGoPrevMonth) return;
    setState(() {
      _displayedMonth = DateTime(
        _displayedMonth.year,
        _displayedMonth.month - 1,
      );
    });
  }

  void _nextMonth() {
    if (!_canGoNextMonth) return;
    setState(() {
      _displayedMonth = DateTime(
        _displayedMonth.year,
        _displayedMonth.month + 1,
      );
    });
  }

  void _pickDay(DateTime day) {
    final normalized = _dateOnly(day);
    if (normalized.isAfter(_todayDay)) return;
    widget.onSelect(normalized);
  }

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final colors = type.colors;
    final strings = KitTheme.stringsOf(context);
    final yesterday = _dateOnly(
      DateTime(_todayDay.year, _todayDay.month, _todayDay.day - 1),
    );
    final firstOfMonth = DateTime(_displayedMonth.year, _displayedMonth.month);
    final daysInMonth = DateTime(
      _displayedMonth.year,
      _displayedMonth.month + 1,
      0,
    ).day;
    // Monday = 1 -> 0 leading empty cells; Sunday = 7 -> 6 leading empty cells.
    final leadingBlanks = firstOfMonth.weekday - 1;
    final totalCells = leadingBlanks + daysInMonth;
    final rowCount = (totalCells + 6) ~/ 7;
    final inline = widget.onBack != null;
    Widget shortcut(String label, DateTime date) => KitTextControl(
      label,
      selected: _selectedDay == date,
      onTap: () => _pickDay(date),
      alignment: inline ? Alignment.centerLeft : Alignment.center,
      padding: inline ? EdgeInsets.zero : null,
      trailing: inline && _selectedDay == date ? const KitCheckIcon() : null,
      trailingAtEnd: inline,
      weight: inline ? 700 : null,
    );

    return ColoredBox(
      color: colors.field,
      child: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KitSheetHeader(
                title: widget.title ?? strings.expenseDateTitle,
                onDismiss: widget.onDismiss,
                onBack: widget.onBack,
              ),
              if (inline)
                SizedBox(height: 1, child: ColoredBox(color: colors.hairline)),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (inline) ...[
                      shortcut(strings.today, _todayDay),
                      shortcut(strings.yesterday, yesterday),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 1,
                        child: ColoredBox(color: colors.hairline),
                      ),
                    ] else
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          shortcut(strings.today, _todayDay),
                          shortcut(strings.yesterday, yesterday),
                        ],
                      ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        KitControl(
                          label: strings.previousMonth,
                          onTap: _canGoPrevMonth ? _previousMonth : null,
                          child: Opacity(
                            opacity: _canGoPrevMonth ? 1 : 0.35,
                            child: const RotatedBox(
                              quarterTurns: 1,
                              child: KitChevronIcon(),
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            '${strings.monthNames[_displayedMonth.month - 1]} ${_displayedMonth.year}',
                            style: type.style(16, weight: 700),
                            textAlign: TextAlign.center,
                          ),
                        ),
                        KitControl(
                          label: strings.nextMonth,
                          onTap: _canGoNextMonth ? _nextMonth : null,
                          child: Opacity(
                            opacity: _canGoNextMonth ? 1 : 0.35,
                            child: const RotatedBox(
                              quarterTurns: 3,
                              child: KitChevronIcon(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    LayoutBuilder(
                      builder: (context, box) {
                        final cellWidth = (box.maxWidth / 7).clamp(
                          48.0,
                          double.infinity,
                        );
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (box.maxWidth < 336)
                              Text(
                                strings.calendarOffscreen,
                                style: type.caption,
                              ),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      for (final header
                                          in strings.weekdayHeaders)
                                        SizedBox(
                                          width: cellWidth,
                                          child: Text(
                                            header,
                                            textAlign: TextAlign.center,
                                            style: type.caption,
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  for (var row = 0; row < rowCount; row++)
                                    Row(
                                      children: [
                                        for (var col = 0; col < 7; col++)
                                          SizedBox(
                                            width: cellWidth,
                                            child: _dayCell(
                                              type: type,
                                              strings: strings,
                                              cellIndex: row * 7 + col,
                                              leadingBlanks: leadingBlanks,
                                              daysInMonth: daysInMonth,
                                            ),
                                          ),
                                      ],
                                    ),
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dayCell({
    required KitTypography type,
    required KitStrings strings,
    required int cellIndex,
    required int leadingBlanks,
    required int daysInMonth,
  }) {
    final dayNumber = cellIndex - leadingBlanks + 1;
    if (dayNumber < 1 || dayNumber > daysInMonth) {
      return const SizedBox(height: 48);
    }
    final date = DateTime(
      _displayedMonth.year,
      _displayedMonth.month,
      dayNumber,
    );
    final disabled = date.isAfter(_todayDay);
    final selected = date == _selectedDay;
    final isToday = date == _todayDay;
    final colors = type.colors;
    final diameter = MediaQuery.textScalerOf(context).scale(14) > 21
        ? 44.0
        : 32.0;
    final dayLabelSize = selected || isToday ? diameter : 44.0;

    return Semantics(
      button: true,
      enabled: !disabled,
      selected: selected,
      label: strings.formatCalendarDayLabel(
        dayNumber,
        _displayedMonth.month,
        _displayedMonth.year,
      ),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: disabled ? null : () => _pickDay(date),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Center(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: selected ? colors.ink : null,
                shape: BoxShape.circle,
                border: isToday && !selected
                    ? Border.all(color: colors.ink, width: 1.5)
                    : null,
              ),
              child: SizedBox(
                width: dayLabelSize,
                height: dayLabelSize,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      strings.calendarDayNumber(dayNumber),
                      style: type.style(
                        14,
                        weight: selected || isToday ? 700 : 500,
                        color: selected
                            ? colors.field
                            : disabled
                            ? colors.hairline
                            : colors.ink,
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
