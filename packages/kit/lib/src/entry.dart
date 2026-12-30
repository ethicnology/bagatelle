import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:primitives/primitives.dart';

import 'amount.dart';
import 'controls.dart';
import 'icons.dart';
import 'scaffold.dart';
import 'strings.dart';
import 'theme.dart';
import 'totems.dart';

class KitKineticAmount extends StatelessWidget {
  const KitKineticAmount({
    super.key,
    required this.amount,
    this.frozenEquivalent,
    this.rateLabel,
    this.provisionalOffline = false,
  });

  final KitAmount amount;
  final KitAmount? frozenEquivalent;
  final String? rateLabel;
  final bool provisionalOffline;

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final strings = KitTheme.stringsOf(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: MediaQuery.textScalerOf(context).scale(74),
          child: Center(
            child: KitFormattedAmount(amount: amount, style: type.amountHero),
          ),
        ),
        if (provisionalOffline)
          Text(strings.provisionalOfflineRate, style: type.caption)
        else if (frozenEquivalent case final equivalent?)
          KitFormattedAmount(
            amount: equivalent,
            prefix: '≈ ',
            semanticPrefix: strings.frozenRateApprox,
            style: type.style(16, color: type.colors.secondary),
          ),
        if (rateLabel case final label?)
          Text(label, style: type.caption, textAlign: TextAlign.center),
      ],
    );
  }
}

/// Split allocation mode inside [KitKineticKeypadSheet].
enum KitSplitMode { equal, parts, exactAmounts, percentages }

/// Labels and draft intents for the mobile split editor. Amounts come from the
/// caller's accounting model, never from the layout.
class KitMobileSplit {
  const KitMobileSplit({
    required this.title,
    required this.modeTitles,
    required this.included,
    required this.participants,
    required this.share,
    required this.inputColumn,
    required this.inputLabel,
    required this.status,
    required this.remainderLabel,
    required this.onOpen,
    required this.onClose,
    required this.onToggleParticipant,
    this.reason,
    this.remainder,
    this.percentageRemainder,
    this.onDistributeRemainder,
  });

  final String title, participants, share, inputColumn, status, remainderLabel;
  final List<String> modeTitles;
  final Set<MemberId> included;
  final String Function(String name) inputLabel;
  final String? reason, percentageRemainder;
  final KitAmount? remainder;
  final VoidCallback onOpen;
  final ValueChanged<bool> onClose;
  final ValueChanged<MemberId> onToggleParticipant;
  final VoidCallback? onDistributeRemainder;
}

/// Localized labels and active display values for the mobile entry composition.
class KitMobileEntry {
  const KitMobileEntry({
    required this.fiat,
    required this.segmentLabels,
    required this.amount,
    required this.enterAmount,
    required this.finish,
    required this.finishLong,
    required this.provisionalRate,
    required this.title,
    required this.payer,
    required this.payerCaption,
    required this.split,
    required this.categoryLabel,
    required this.calendar,
    required this.payerMark,
    this.perPerson,
    this.startWithKeypad = true,
    required this.splitEditor,
  });

  final KitPocket fiat;
  final ({String title, String destination}) Function(KitPocket) segmentLabels;
  final KitAmount? amount;
  final String enterAmount,
      finish,
      finishLong,
      provisionalRate,
      title,
      payer,
      payerCaption,
      split,
      categoryLabel;
  final Widget payerMark;
  final bool startWithKeypad;
  final KitMobileSplit splitEditor;
  final String? perPerson;
  final Widget Function(VoidCallback onBack) calendar;
}

/// One opaque sheet with controlled draft values and in-place sub-views.
class KitKineticKeypadSheet extends StatefulWidget {
  const KitKineticKeypadSheet({
    super.key,
    required this.amount,
    required this.titleController,
    required this.kind,
    required this.onKindChanged,
    required this.onDigitsChanged,
    required this.onDismiss,
    this.onBack,
    this.onPocket,
    this.onToggleBitcoinUnit,
    this.onPasteBolt11,
    this.onPayer,
    this.onBeneficiary,
    this.onSubmit,
    this.busy = false,
    this.submitError,
    this.payer,
    this.beneficiary,
    this.participants = const [],
    this.onWeightChanged,
    this.onResetWeights,
    this.onClearWeights,
    this.frozenEquivalent,
    this.rateLabel,
    this.inlineHint,
    this.provisionalOffline = false,
    this.submitLabel,
    this.maxIntegerDigits = 12,
    this.isEditing = false,
    this.category,
    this.onCategoryChanged,
    this.dateLabel,
    this.onPickDate,
    this.splitMode = KitSplitMode.equal,
    this.onSplitModeChanged,
    this.participantShares,
    this.exactAmountControllers,
    this.onExactAmountChanged,
    this.remainingAmount,
    this.remainingIsZero,
    this.percentageControllers,
    this.participantPercentageDigits,
    this.onPercentageChanged,
    this.totalPercentageLabel,
    this.percentageIsComplete,
    this.onAddParticipant,
    this.mobile,
  }) : assert(maxIntegerDigits > 0);

  final KitAmount amount;
  final TextEditingController titleController;
  final ExpenseKind kind;
  final ValueChanged<ExpenseKind> onKindChanged;
  final ValueChanged<String> onDigitsChanged;
  final VoidCallback onDismiss;
  final VoidCallback? onBack;
  final VoidCallback? onPocket;
  final VoidCallback? onToggleBitcoinUnit;
  final VoidCallback? onPasteBolt11;
  final VoidCallback? onPayer;
  final VoidCallback? onBeneficiary;
  final FutureOr<void> Function()? onSubmit;
  final bool busy;
  final String? submitError;
  final String? payer;
  final String? beneficiary;
  final List<KitSplitParticipant> participants;
  final void Function(MemberId id, int weight)? onWeightChanged;
  final VoidCallback? onResetWeights;
  final VoidCallback? onClearWeights;
  final KitAmount? frozenEquivalent;
  final String? rateLabel;
  final Widget? inlineHint;
  final bool provisionalOffline;
  final String? submitLabel;
  final int maxIntegerDigits;
  final bool isEditing;
  final KitCategoryKind? category;
  final ValueChanged<KitCategoryKind>? onCategoryChanged;
  final String? dateLabel;
  final VoidCallback? onPickDate;
  final KitSplitMode splitMode;
  final ValueChanged<KitSplitMode>? onSplitModeChanged;
  final Map<MemberId, KitAmount>? participantShares;
  final Map<MemberId, TextEditingController>? exactAmountControllers;
  final void Function(MemberId id, String raw)? onExactAmountChanged;
  final KitAmount? remainingAmount;
  final bool? remainingIsZero;
  final Map<MemberId, TextEditingController>? percentageControllers;
  final Map<MemberId, String>? participantPercentageDigits;
  final void Function(MemberId id, String raw)? onPercentageChanged;
  final String? totalPercentageLabel;
  final bool? percentageIsComplete;
  final VoidCallback? onAddParticipant;
  final KitMobileEntry? mobile;

  @override
  State<KitKineticKeypadSheet> createState() => _KitKineticKeypadSheetState();
}

enum _EntryPage { main, kind, options, calendar, category }

class _KitKineticKeypadSheetState extends State<KitKineticKeypadSheet> {
  _EntryPage _page = _EntryPage.main;
  final _keyboard = FocusNode(debugLabel: 'Expense amount');
  final _description = FocusNode(debugLabel: 'Expense description');
  final _descriptionKey = const ValueKey('kit-entry-description');
  final _mobileScroll = ScrollController();
  late bool _keypadOpen = widget.mobile?.startWithKeypad ?? true;
  final _splitScroll = ScrollController();

  bool _triedSubmit = false;

  @override
  void initState() {
    super.initState();
    _description.addListener(_descriptionFocusChanged);
  }

  void _descriptionFocusChanged() {
    if (_description.hasFocus) _closeKeypad();
  }

  void _closeKeypad() {
    if (widget.mobile != null && _keypadOpen) {
      setState(() => _keypadOpen = false);
    }
  }

  void _openKeypad() {
    _keyboard.requestFocus();
    if (!_keypadOpen) {
      setState(() => _keypadOpen = true);
      if (_mobileScroll.hasClients) _mobileScroll.jumpTo(0);
    }
  }

  String? _validation(KitStrings strings) {
    if (!widget.amount.hasPositiveAmount) {
      return strings.enterPositiveAmount;
    }
    if (widget.kind == ExpenseKind.advance) {
      if (widget.beneficiary == null) return strings.chooseBeneficiary;
    } else if (widget.onWeightChanged != null &&
        !widget.participants.any((participant) => participant.weight > 0)) {
      return strings.chooseAtLeastOneParticipant;
    }
    return widget.submitError;
  }

  FutureOr<void> _submit() {
    if (widget.busy) return null;
    final strings = KitTheme.stringsOf(context);
    if (_validation(strings) != null) {
      setState(() => _triedSubmit = true);
      return null;
    }
    if (_triedSubmit) setState(() => _triedSubmit = false);
    return widget.onSubmit?.call();
  }

  @override
  void dispose() {
    _mobileScroll.dispose();
    _splitScroll.dispose();
    _description.removeListener(_descriptionFocusChanged);
    _description.dispose();
    _keyboard.dispose();
    super.dispose();
  }

  String _kind(ExpenseKind kind, KitStrings strings) => switch (kind) {
    ExpenseKind.expense => strings.expenseKindExpense,
    ExpenseKind.advance => strings.expenseKindAdvance,
    ExpenseKind.refund => strings.expenseKindRefund,
  };

  void _show(_EntryPage page) {
    if (page == _EntryPage.options && _page != _EntryPage.options) {
      _mobileSplitEditor?.onOpen();
    }
    _keyboard.requestFocus();
    if (page != _EntryPage.main) _closeKeypad();
    setState(() => _page = page);
  }

  KitMobileSplit? get _mobileSplitEditor =>
      widget.kind == ExpenseKind.advance ? null : widget.mobile?.splitEditor;

  void _back() {
    if (_page == _EntryPage.options) _mobileSplitEditor?.onClose(false);
    _show(_EntryPage.main);
  }

  KeyEventResult _keyEvent(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape && event is KeyDownEvent) {
      _page == _EntryPage.main ? widget.onDismiss() : _back();
      return KeyEventResult.handled;
    }
    final pressed = HardwareKeyboard.instance;
    if (_page != _EntryPage.main ||
        _description.hasFocus ||
        pressed.isControlPressed ||
        pressed.isMetaPressed ||
        pressed.isAltPressed) {
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (event is KeyDownEvent) _submit();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.backspace) {
      _type(null);
      return KeyEventResult.handled;
    }
    final character = event.character;
    if (character == null || !RegExp(r'^[0-9,.]$').hasMatch(character)) {
      return KeyEventResult.ignored;
    }
    _type(character);
    return KeyEventResult.handled;
  }

  int _effectiveDecimals(KitPocket pocket) => pocket.isSats
      ? (KitTheme.bitcoinUnitOf(context) == BitcoinUnit.btc ? 8 : 0)
      : pocket.decimals;

  void _type(String? key) {
    final raw = widget.amount.raw;
    final precision = _effectiveDecimals(widget.amount.pocket);
    if (key == null) {
      if (raw.isNotEmpty) {
        widget.onDigitsChanged(raw.substring(0, raw.length - 1));
      }
      return;
    }
    if (key == ',' || key == '.') {
      if (precision > 0 && !raw.contains(',') && !raw.contains('.')) {
        final separator = KitTheme.stringsOf(context).decimalSeparator;
        widget.onDigitsChanged('${raw.isEmpty ? '0' : raw}$separator');
      }
      return;
    }
    final next = (raw + key).replaceFirst(RegExp(r'^0+(?=\d)'), '');
    final parts = next.replaceAll('.', ',').split(',');
    if (parts.first.length > widget.maxIntegerDigits ||
        (parts.length > 1 && parts.last.length > precision)) {
      return;
    }
    widget.onDigitsChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final strings = KitTheme.stringsOf(context);
    final inset = MediaQuery.maybeOf(context)?.viewInsets.bottom ?? 0;
    final noMotion = KitMotion.reduced(context);
    return Focus(
      focusNode: _keyboard,
      autofocus: true,
      onKeyEvent: _keyEvent,
      child: PopScope(
        canPop: _page == _EntryPage.main,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _page != _EntryPage.main) _back();
        },
        child: ColoredBox(
          color: type.colors.field,
          child: SafeArea(
            child: Padding(
              padding: EdgeInsets.only(bottom: inset),
              child: AnimatedSwitcher(
                duration: noMotion ? Duration.zero : KitMotion.sheetDuration,
                transitionBuilder: (child, animation) => SlideTransition(
                  position: animation.drive(
                    Tween(begin: const Offset(.05, 0), end: Offset.zero),
                  ),
                  child: child,
                ),
                child: switch (_page) {
                  _EntryPage.kind => Column(
                    key: const ValueKey('kind-picker'),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      KitSheetHeader(
                        onDismiss: widget.onDismiss,
                        onBack: _back,
                        title: strings.expenseKindPickerTitle,
                      ),
                      for (final kind in ExpenseKind.values)
                        KitTextControl(
                          _kind(kind, strings),
                          selected: widget.kind == kind,
                          onTap: () {
                            widget.onKindChanged(kind);
                            _back();
                          },
                        ),
                    ],
                  ),
                  _EntryPage.options => switch (_mobileSplitEditor) {
                    final editor? => _mobileSplit(type, strings, editor),
                    null => _options(type, strings),
                  },
                  _EntryPage.calendar => KeyedSubtree(
                    key: const ValueKey('expense-calendar'),
                    child: widget.mobile!.calendar(_back),
                  ),
                  _EntryPage.category => Column(
                    key: const ValueKey('expense-categories'),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      KitSheetHeader(
                        title: widget.mobile!.categoryLabel,
                        onDismiss: widget.onDismiss,
                        onBack: _back,
                      ),
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            for (final category in KitCategoryKind.values)
                              KitTextControl(
                                strings.categoryLabel(category),
                                selected: widget.category == category,
                                onTap: () {
                                  widget.onCategoryChanged?.call(category);
                                  _back();
                                },
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  _EntryPage.main => LayoutBuilder(
                    key: const ValueKey('entry'),
                    builder: (context, constraints) {
                      if (widget.mobile case final mobile?) {
                        return _mobileEntry(
                          mobile,
                          type,
                          strings,
                          inset,
                          constraints.maxHeight,
                        );
                      }
                      // Keep SingleChildScrollView permanently mounted so
                      // Android viewInsets changes never unmount/recreate
                      // EditableTextState and kill the IME connection.
                      final largeText =
                          MediaQuery.textScalerOf(context).scale(16) > 16 * 1.2;
                      final scroll =
                          inset > 0 ||
                          largeText ||
                          MediaQuery.sizeOf(context).height < 640;
                      return SingleChildScrollView(
                        physics: scroll
                            ? const ClampingScrollPhysics()
                            : const NeverScrollableScrollPhysics(),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.hasBoundedHeight
                                ? constraints.maxHeight
                                : 0,
                          ),
                          child: _entry(type, strings),
                        ),
                      );
                    },
                  ),
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _mobileEntry(
    KitMobileEntry mobile,
    KitTypography type,
    KitStrings strings,
    double inset,
    double availableHeight,
  ) {
    final pocket = widget.amount.pocket;
    final advance = widget.kind == ExpenseKind.advance;
    final scale = MediaQuery.textScalerOf(context).scale(15) / 15;
    final short = MediaQuery.sizeOf(context).height <= 700;
    final compact = short || scale >= 1.5;
    final showPad = _keypadOpen && inset == 0;
    // The global repayment banner can leave too little room for a fixed
    // keypad and an independently scrolling amount on short, scaled screens.
    final inlinePad = showPad && availableHeight < 470;
    final separateFinish = showPad && (!short || scale >= 1.5);
    final keypadOnly = showPad && scale >= 1.5;
    final showDate = !showPad || !compact;
    final separateDate = showDate && scale > 1.2;
    final unit = KitTheme.bitcoinUnitOf(context);
    final equivalent = widget.frozenEquivalent;
    final validation = _validation(strings);
    final submit = widget.submitLabel ?? strings.addButton;
    final title = widget.kind == ExpenseKind.expense
        ? widget.isEditing
              ? strings.editExpenseTitle
              : strings.newExpenseTitle
        : _kind(widget.kind, strings);
    final summary = [
      if (mobile.amount case final amount?)
        amount.plainTextFor(
          unit,
          groupSeparator: strings.groupSeparator,
          decimalSeparator: strings.decimalSeparator,
        ),
      mobile.payer,
      if (!advance) mobile.split,
    ].join(' · ');
    final date = KitTextControl(
      widget.dateLabel ?? strings.today,
      label: strings.dateSemantic(widget.dateLabel ?? strings.today),
      onTap: () => _show(_EntryPage.calendar),
      size: 13,
      secondary: true,
    );
    final currencies = KitPocketSelector(
      pockets: [mobile.fiat, KitPocket.sats],
      active: pocket,
      onChanged: (value) {
        if (pocket.code != value.code) widget.onPocket?.call();
      },
      segmentLabels: mobile.segmentLabels,
    );
    final finish = KitTextControl(
      separateFinish ? mobile.finishLong : mobile.finish,
      onTap: _closeKeypad,
      secondary: !separateFinish,
      fitSingleLine: true,
      size: 13,
    );
    final payer = KitTextControl(
      mobile.payerCaption,
      leading: mobile.payerMark,
      onTap: widget.onPayer == null
          ? null
          : () {
              _closeKeypad();
              widget.onPayer!();
            },
      secondary: true,
      size: 13,
    );
    final split = switch (mobile.perPerson) {
      final share? when !advance => ColoredBox(
        color: type.colors.ink.withValues(alpha: .09),
        child: KitControl(
          label: '${mobile.split} · $share',
          onTap: () => _show(_EntryPage.options),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Wrap(
            spacing: 4,
            alignment: WrapAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      mobile.split,
                      style: type.style(13, weight: 700),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text('·', style: type.style(13, weight: 700)),
                ],
              ),
              Text(share, style: type.style(13, weight: 700)),
            ],
          ),
        ),
      ),
      _ => KitTextControl(
        advance
            ? (widget.beneficiary == null
                  ? strings.toWhom
                  : strings.toBeneficiary(widget.beneficiary!))
            : mobile.split,
        onTap: advance ? widget.onBeneficiary : () => _show(_EntryPage.options),
        secondary: true,
        size: 13,
      ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KitSheetHeader(
          onDismiss: widget.onDismiss,
          contents: KitTextControl(
            title,
            onTap: () => _show(_EntryPage.kind),
            trailing: const KitChevronIcon(),
            alignment: Alignment.centerLeft,
            fitSingleLine: true,
            weight: 800,
            size: 16,
          ),
        ),
        SizedBox(height: 1, child: ColoredBox(color: type.colors.hairline)),
        Expanded(
          child: RawScrollbar(
            controller: _mobileScroll,
            thumbVisibility: !showPad && compact,
            thumbColor: type.colors.secondary,
            child: NotificationListener<ScrollStartNotification>(
              onNotification: (notification) {
                if (!inlinePad && notification.dragDetails != null) {
                  _closeKeypad();
                }
                return false;
              },
              child: SingleChildScrollView(
                controller: _mobileScroll,
                physics: showPad ? const AlwaysScrollableScrollPhysics() : null,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (separateDate) ...[date, const SizedBox(height: 4)],
                    Row(
                      children: [
                        if (showDate && !separateDate) ...[
                          Expanded(child: date),
                          const SizedBox(width: 8),
                        ],
                        Expanded(flex: 2, child: currencies),
                        if (showPad && !separateFinish) ...[
                          const SizedBox(width: 8),
                          Expanded(child: finish),
                        ],
                      ],
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: KitControl(
                            key: const ValueKey('kit-mobile-amount-control'),
                            onTap: _openKeypad,
                            label:
                                '${mobile.enterAmount} · ${mobile.amount?.spokenIn(context) ?? pocket.spokenIn(context, KitTheme.bitcoinUnitOf(context))}',
                            alignment: Alignment.centerLeft,
                            child: KitFormattedAmount(
                              amount: widget.amount,
                              style: type.style(
                                short
                                    ? 26
                                    : scale >= 1.5
                                    ? 34
                                    : 46,
                                weight: 800,
                              ),
                              keepWhole: true,
                            ),
                          ),
                        ),
                        if (pocket.isSats && widget.onToggleBitcoinUnit != null)
                          KitTextControl(
                            unit == BitcoinUnit.sats ? 'BTC' : 'sats',
                            label: unit == BitcoinUnit.sats
                                ? strings.switchToBtc
                                : strings.switchToSats,
                            onTap: widget.onToggleBitcoinUnit,
                            size: 13,
                          ),
                      ],
                    ),
                    if (inlinePad) ...[
                      if (separateFinish) finish,
                      Column(
                        key: const ValueKey('kit-entry-keypad'),
                        children: _keys(type, strings, pocket, height: 48),
                      ),
                    ],
                    Offstage(
                      key: const ValueKey('kit-mobile-description-section'),
                      offstage: keypadOnly,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (widget.provisionalOffline ||
                              equivalent != null ||
                              widget.rateLabel != null)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (widget.provisionalOffline)
                                    Text(
                                      mobile.provisionalRate,
                                      style: type.caption,
                                    )
                                  else if (equivalent != null)
                                    KitFormattedAmount(
                                      amount: equivalent,
                                      prefix: '≈ ',
                                      style: type.caption,
                                    ),
                                  if (widget.rateLabel case final label?)
                                    Semantics(
                                      liveRegion: true,
                                      child: Text(label, style: type.caption),
                                    ),
                                ],
                              ),
                            ),
                          const SizedBox(height: 4),
                          Text(
                            mobile.title,
                            style: type.style(13, weight: 700),
                          ),
                          const SizedBox(height: 4),
                          KitTextInput(
                            key: _descriptionKey,
                            label: mobile.title,
                            controller: widget.titleController,
                            placeholder: strings.whatWasIt,
                            focusNode: _description,
                            outlined: true,
                            onSubmitted: (_) {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted && _mobileScroll.hasClients) {
                                  _mobileScroll.jumpTo(0);
                                }
                              });
                            },
                          ),
                        ],
                      ),
                    ),
                    if (widget.inlineHint case final hint? when !showPad) hint,
                    if (!showPad || !compact) ...[
                      const SizedBox(height: 8),
                      if (scale <= 1.35)
                        Row(
                          children: [
                            Expanded(child: payer),
                            const SizedBox(width: 8),
                            Expanded(child: split),
                          ],
                        )
                      else ...[
                        payer,
                        const SizedBox(height: 8),
                        split,
                      ],
                      if (widget.category case final category?)
                        KitTextControl(
                          strings.categoryLabel(category),
                          leading: KitCategoryIcon(category: category),
                          label:
                              '${mobile.categoryLabel} : ${strings.categoryLabel(category)}',
                          trailing: const KitNextIcon(),
                          trailingAtEnd: true,
                          alignment: Alignment.centerLeft,
                          padding: EdgeInsets.zero,
                          onTap: () => _show(_EntryPage.category),
                        ),
                      if (advance)
                        KitTextControl(
                          strings.optionsAndSplitTitle,
                          onTap: () => _show(_EntryPage.options),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        if (separateFinish && !inlinePad)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: finish,
          ),
        if (showPad && !inlinePad)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Column(
              key: const ValueKey('kit-entry-keypad'),
              children: _keys(type, strings, pocket, height: 48),
            ),
          ),
        SizedBox(height: 1, child: ColoredBox(color: type.colors.hairline)),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (inset == 0) ...[
                Text(
                  summary,
                  style: type.style(12, color: type.colors.secondary),
                ),
                const SizedBox(height: 8),
              ],
              if (validation != null) ...[
                Semantics(
                  liveRegion: true,
                  child: Text(validation, style: type.caption),
                ),
                const SizedBox(height: 8),
              ],
              KitControl(
                label: '$submit ${mobile.amount?.spokenIn(context) ?? ''}'
                    .trim(),
                onTap: validation != null || widget.onSubmit == null
                    ? null
                    : _submit,
                busy: widget.busy,
                primary: true,
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 12,
                ),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 5,
                  children: [
                    Text(
                      submit,
                      style: type.style(
                        16,
                        weight: 800,
                        color: validation == null
                            ? type.colors.field
                            : type.colors.secondary,
                      ),
                    ),
                    if (mobile.amount case final amount?)
                      KitFormattedAmount(
                        amount: amount,
                        style: type.style(
                          16,
                          weight: 800,
                          color: validation == null
                              ? type.colors.field
                              : type.colors.secondary,
                        ),
                        keepWhole: true,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _entry(KitTypography type, KitStrings strings) {
    final pocket = widget.amount.pocket;
    final advance = widget.kind == ExpenseKind.advance;
    final included = widget.participants.where((p) => p.weight > 0).length;
    final splitSummary = switch (included) {
      0 when widget.participants.isNotEmpty => strings.forNobody,
      _ when included == widget.participants.length => strings.forEveryone,
      _ => strings.forCountOfTotal(included, widget.participants.length),
    };
    final entryTitle = widget.kind == ExpenseKind.expense
        ? (widget.isEditing
              ? strings.editExpenseTitle
              : strings.newExpenseTitle)
        : _kind(widget.kind, strings);
    final optionsLabel = advance
        ? '${_payerLabel(strings)} ›'
        : '${_payerLabel(strings)} · $splitSummary ›';
    final effectiveDateLabel = widget.dateLabel ?? strings.todayShort;
    final validation = _validation(strings);
    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KitSheetHeader(
          key: const ValueKey('kit-entry-navigation'),
          onDismiss: widget.onDismiss,
          onBack: widget.onBack,
          contents: Row(
            children: [
              Expanded(
                flex: 3,
                child: KitTextControl(
                  entryTitle,
                  label: strings.expenseKindSemantic(
                    _kind(widget.kind, strings),
                  ),
                  size: 14,
                  trailing: const KitChevronIcon(),
                  onTap: () => _show(_EntryPage.kind),
                ),
              ),
              if (widget.dateLabel != null || widget.onPickDate != null)
                Flexible(
                  child: KitTextControl(
                    effectiveDateLabel,
                    label: strings.dateSemantic(effectiveDateLabel),
                    size: 13,
                    onTap: widget.onPickDate,
                  ),
                ),
              if (pocket.isSats && widget.onToggleBitcoinUnit != null)
                KitControl(
                  label: KitTheme.bitcoinUnitOf(context) == BitcoinUnit.sats
                      ? strings.switchToBtc
                      : strings.switchToSats,
                  onTap: widget.onToggleBitcoinUnit,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    KitTheme.bitcoinUnitOf(context) == BitcoinUnit.sats
                        ? 'BTC'
                        : 'sats',
                    style: type.style(
                      12,
                      weight: 700,
                      color: type.colors.secondary,
                    ),
                  ),
                ),
              KitControl(
                label: strings.pocketSemantic(
                  pocket.isSats
                      ? (KitTheme.bitcoinUnitOf(context) == BitcoinUnit.btc
                            ? 'BTC'
                            : 'sats')
                      : pocket.spokenUnit,
                ),
                onTap: widget.onPocket,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: KitPocketLabel(
                  pocket,
                  style: type.style(13, weight: 700),
                ),
              ),
            ],
          ),
        ),
        Padding(
          key: const ValueKey('kit-entry-amount'),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (pocket.isSats && widget.onToggleBitcoinUnit != null)
                KitControl(
                  label: KitTheme.bitcoinUnitOf(context) == BitcoinUnit.sats
                      ? strings.amountInSatsTapToBtc
                      : strings.amountInBtcTapToSats,
                  onTap: widget.onToggleBitcoinUnit,
                  child: KitKineticAmount(
                    amount: widget.amount,
                    frozenEquivalent: widget.frozenEquivalent,
                    rateLabel: widget.rateLabel,
                    provisionalOffline: widget.provisionalOffline,
                  ),
                )
              else
                KitKineticAmount(
                  amount: widget.amount,
                  frozenEquivalent: widget.frozenEquivalent,
                  rateLabel: widget.rateLabel,
                  provisionalOffline: widget.provisionalOffline,
                ),
              Row(
                key: const ValueKey('kit-entry-shortcuts'),
                children: [
                  Expanded(
                    flex: 3,
                    child: KitTextInput(
                      key: _descriptionKey,
                      controller: widget.titleController,
                      label: strings.whatWasIt,
                      focusNode: _description,
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: KitControl(
                      label: optionsLabel,
                      onTap: () => _show(_EntryPage.options),
                      child: Text(
                        optionsLabel,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: type.style(13, weight: 700),
                      ),
                    ),
                  ),
                ],
              ),
              if (widget.onCategoryChanged case final onCategory?)
                KitCategoryStrip(
                  selected: widget.category,
                  onSelected: onCategory,
                ),
              if (advance)
                KitTextControl(
                  widget.beneficiary == null
                      ? strings.toWhom
                      : strings.toBeneficiary(widget.beneficiary!),
                  onTap: widget.onBeneficiary,
                ),
            ],
          ),
        ),
        Padding(
          key: const ValueKey('kit-entry-keypad'),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              ..._keys(type, strings, pocket),
              const SizedBox(height: 8),
              if (_triedSubmit && validation != null)
                Semantics(liveRegion: true, child: Text(validation)),
              SizedBox(
                height: 54,
                child: KitTextControl(
                  widget.submitLabel ?? strings.addButton,
                  onTap: widget.onSubmit == null ? null : _submit,
                  busy: widget.busy,
                  primary: true,
                  size: 17,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _payerLabel(KitStrings strings) {
    final payer = widget.payer ?? strings.defaultPayerYou;
    return switch (widget.kind) {
      ExpenseKind.expense => strings.paidBy(payer),
      ExpenseKind.refund => strings.receivedBy(payer),
      ExpenseKind.advance => strings.fromPayer(payer),
    };
  }

  BigInt _parseDraftUnits(KitAmount amount) {
    final decimals = _effectiveDecimals(amount.pocket);
    final clean = amount.raw
        .replaceAll('.', ',')
        .replaceAll(RegExp(r'[^0-9,]'), '');
    if (clean.isEmpty) return BigInt.zero;
    final parts = clean.split(',');
    final whole = BigInt.tryParse(parts.first) ?? BigInt.zero;
    final scale = BigInt.from(10).pow(decimals);
    if (decimals == 0 || parts.length == 1) return whole * scale;
    final fracStr = parts[1].padRight(decimals, '0').substring(0, decimals);
    final frac = BigInt.tryParse(fracStr) ?? BigInt.zero;
    return whole * scale + frac;
  }

  KitAmount? _shareFor(KitSplitParticipant participant, int totalWeight) {
    final supplied = widget.participantShares?[participant.id];
    if (supplied != null) return supplied;
    if (totalWeight <= 0 || participant.weight <= 0) {
      return KitAmount(BigInt.zero, widget.amount.pocket);
    }
    final total = _parseDraftUnits(widget.amount);
    if (total == BigInt.zero) {
      return KitAmount(BigInt.zero, widget.amount.pocket);
    }
    final share =
        (total * BigInt.from(participant.weight)) ~/ BigInt.from(totalWeight);
    return KitAmount(share, widget.amount.pocket);
  }

  Widget _mobileSplit(
    KitTypography type,
    KitStrings strings,
    KitMobileSplit editor,
  ) {
    final editable = widget.splitMode != KitSplitMode.equal;
    final scale = MediaQuery.textScalerOf(context).scale(15);
    final stacked =
        scale > 20 ||
        (widget.splitMode == KitSplitMode.parts &&
            MediaQuery.sizeOf(context).width < 370);
    final modifier = editor.reason != null;
    Widget rule() =>
        SizedBox(height: 1, child: ColoredBox(color: type.colors.hairline));
    Widget heading(String text) => Text(
      text,
      style: type.style(12, weight: 700, color: type.colors.secondary),
    );
    return Column(
      key: const ValueKey('mobile-split'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KitSheetHeader(
          title: editor.title,
          onDismiss: widget.onDismiss,
          onBack: _back,
        ),
        rule(),
        Expanded(
          child: RawScrollbar(
            controller: _splitScroll,
            thumbVisibility: stacked,
            thumbColor: type.colors.secondary,
            child: ListView(
              controller: _splitScroll,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.maxWidth < 384 && scale > 20
                        ? 384.0
                        : constraints.maxWidth;
                    return SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: width,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(color: type.colors.hairline),
                            ),
                          ),
                          child: Row(
                            children: [
                              for (final mode in KitSplitMode.values)
                                Expanded(
                                  child: KitControl(
                                    label: strings.splitModeLabel(mode),
                                    selected: mode == widget.splitMode,
                                    onTap: () {
                                      _keyboard.requestFocus();
                                      widget.onSplitModeChanged?.call(mode);
                                    },
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        border: Border(
                                          bottom: BorderSide(
                                            color: mode == widget.splitMode
                                                ? type.colors.ink
                                                : const Color(0x00000000),
                                            width: 3,
                                          ),
                                        ),
                                      ),
                                      child: SizedBox(
                                        width: double.infinity,
                                        child: ConstrainedBox(
                                          constraints: const BoxConstraints(
                                            minHeight: 48,
                                          ),
                                          child: Center(
                                            child: Text(
                                              editor.modeTitles[mode.index],
                                              textAlign: TextAlign.center,
                                              style: type.style(
                                                13,
                                                weight: mode == widget.splitMode
                                                    ? 800
                                                    : 500,
                                                color: mode == widget.splitMode
                                                    ? type.colors.ink
                                                    : type.colors.secondary,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(flex: 3, child: heading(editor.participants)),
                    if (editable && !stacked)
                      Expanded(flex: 2, child: heading(editor.inputColumn)),
                    Expanded(
                      flex: 3,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: heading(editor.share),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                rule(),
                for (final participant in widget.participants)
                  _mobileSplitRow(type, strings, editor, participant, stacked),
                const SizedBox(height: 12),
                rule(),
                const SizedBox(height: 8),
                Semantics(
                  liveRegion: true,
                  child: Wrap(
                    spacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(editor.status, style: type.style(15, weight: 800)),
                      if (editor.remainder case final remaining?)
                        KitFormattedAmount(amount: remaining, keepWhole: true),
                      if (editor.percentageRemainder case final remaining?)
                        Text(remaining, style: type.style(15, weight: 800)),
                    ],
                  ),
                ),
                if (editor.onDistributeRemainder case final distribute?) ...[
                  const SizedBox(height: 8),
                  KitTextControl(
                    editor.remainderLabel,
                    secondary: true,
                    onTap: distribute,
                  ),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  children: [
                    if (widget.onResetWeights case final reset?)
                      KitTextControl(
                        strings.allParticipants,
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        onTap: reset,
                      ),
                    if (widget.onClearWeights case final clear?)
                      KitTextControl(
                        strings.noneParticipants,
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        onTap: clear,
                      ),
                    if (widget.onAddParticipant case final add?)
                      KitTextControl(
                        strings.addParticipant,
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        onTap: add,
                      ),
                  ],
                ),
                if (widget.onPasteBolt11 case final paste?)
                  KitTextControl(
                    strings.pasteBolt11,
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    onTap: paste,
                  ),
              ],
            ),
          ),
        ),
        rule(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (editor.reason case final reason?) ...[
                Semantics(
                  liveRegion: true,
                  child: Text(reason, style: type.caption),
                ),
                const SizedBox(height: 8),
              ],
              KitTextControl(
                strings.apply,
                primary: true,
                onTap: modifier
                    ? null
                    : () {
                        editor.onClose(true);
                        _show(_EntryPage.main);
                      },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _mobileSplitRow(
    KitTypography type,
    KitStrings strings,
    KitMobileSplit editor,
    KitSplitParticipant participant,
    bool stacked,
  ) {
    final id = participant.id;
    final included = editor.included.contains(id);
    final share = widget.participantShares?[id];
    final name = KitControl(
      label:
          '${participant.name}, ${included ? strings.included : strings.excluded}',
      selected: included,
      alignment: Alignment.centerLeft,
      onTap: () => editor.onToggleParticipant(id),
      child: Row(
        children: [
          KitParticipantMark(id: id, initials: participant.initials),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              participant.name,
              style: type.style(
                14,
                weight: 700,
                color: included ? type.colors.ink : type.colors.secondary,
              ),
            ),
          ),
          if (included) const KitCheckIcon(),
        ],
      ),
    );
    Widget? controls;
    if (included && widget.splitMode == KitSplitMode.parts) {
      final weight = widget.onWeightChanged;
      controls = Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          KitTextControl(
            '−',
            label: strings.removeShareFrom(participant.name),
            padding: EdgeInsets.zero,
            onTap: weight != null && participant.weight > 1
                ? () => weight(id, participant.weight - 1)
                : null,
          ),
          Flexible(
            child: Text(
              '${participant.weight}×',
              style: type.style(13, weight: 700),
            ),
          ),
          KitTextControl(
            '+',
            label: strings.addShareTo(participant.name),
            padding: EdgeInsets.zero,
            onTap: weight != null && participant.weight < 10000
                ? () => weight(id, participant.weight + 1)
                : null,
          ),
        ],
      );
    }
    final percent = widget.splitMode == KitSplitMode.percentages;
    if (included &&
        (percent || widget.splitMode == KitSplitMode.exactAmounts)) {
      final controller = (percent
          ? widget.percentageControllers
          : widget.exactAmountControllers)?[id];
      if (controller != null) {
        controls = KitTextInput(
          key: ValueKey((widget.splitMode, id)),
          controller: controller,
          label: editor.inputLabel(participant.name),
          placeholder: '0',
          outlined: true,
          keyboardType: TextInputType.numberWithOptions(
            decimal: percent || _effectiveDecimals(widget.amount.pocket) > 0,
          ),
          onChanged: (value) => percent
              ? widget.onPercentageChanged?.call(id, value)
              : widget.onExactAmountChanged?.call(id, value),
        );
      }
    }
    final canShowShare =
        share != null &&
        (widget.splitMode != KitSplitMode.exactAmounts ||
            share.hasPositiveAmount);
    final result = !included
        ? Text(strings.excludedCap, style: type.caption)
        : canShowShare
        ? KitFormattedAmount(
            amount: share,
            keepWhole: true,
            style: type.style(14, weight: 800),
          )
        : Text('—', style: type.caption);
    final parts = widget.splitMode == KitSplitMode.parts;
    return Padding(
      key: ValueKey('kit-split-row-$id'),
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(flex: 3, child: name),
              if (widget.splitMode != KitSplitMode.equal && !stacked) ...[
                const SizedBox(width: 8),
                if (parts)
                  SizedBox(width: 122, child: controls)
                else
                  Expanded(flex: 2, child: controls ?? const SizedBox()),
              ],
              const SizedBox(width: 8),
              Expanded(
                flex: parts && !stacked ? 2 : 3,
                child: Align(alignment: Alignment.centerRight, child: result),
              ),
            ],
          ),
          if (stacked && controls != null) controls,
        ],
      ),
    );
  }

  Widget _options(KitTypography type, KitStrings strings) {
    final participants = widget.participants;
    final changeWeight = widget.onWeightChanged;
    final changeMode = widget.onSplitModeChanged;
    final totalWeight = participants.fold<int>(0, (sum, p) => sum + p.weight);
    return Column(
      key: const ValueKey('options'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KitSheetHeader(
          title: strings.optionsAndSplitTitle,
          onDismiss: widget.onDismiss,
          onBack: _back,
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              if (widget.kind != ExpenseKind.advance &&
                  participants.isNotEmpty &&
                  (changeWeight != null || changeMode != null)) ...[
                if (changeMode != null) ...[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final mode in KitSplitMode.values)
                          KitTextControl(
                            strings.splitModeLabel(mode),
                            selected: widget.splitMode == mode,
                            size: 13,
                            onTap: () => changeMode(mode),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (widget.splitMode == KitSplitMode.exactAmounts &&
                      widget.remainingAmount != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Semantics(
                        liveRegion: true,
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                strings.remainingToSplitPrefix,
                                overflow: TextOverflow.ellipsis,
                                style: type.style(
                                  13,
                                  weight: 700,
                                  color: widget.remainingIsZero == false
                                      ? KitColors.coral
                                      : type.colors.secondary,
                                ),
                              ),
                            ),
                            Flexible(
                              child: KitFormattedAmount(
                                amount: widget.remainingAmount!,
                                style: type.style(
                                  13,
                                  weight: 700,
                                  color: widget.remainingIsZero == false
                                      ? KitColors.coral
                                      : type.colors.ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (widget.splitMode == KitSplitMode.percentages)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          widget.totalPercentageLabel ??
                              strings.totalPercentDefault,
                          style: type.style(
                            13,
                            weight: 700,
                            color: widget.percentageIsComplete == false
                                ? KitColors.coral
                                : type.colors.secondary,
                          ),
                        ),
                      ),
                    ),
                  if (totalWeight == 0 &&
                      (widget.splitMode == KitSplitMode.equal ||
                          widget.splitMode == KitSplitMode.parts))
                    Semantics(
                      liveRegion: true,
                      child: Text(strings.nobodyShares, style: type.caption),
                    ),
                  for (final participant in participants)
                    _splitRow(
                      type,
                      strings,
                      participant: participant,
                      totalWeight: totalWeight,
                      changeWeight: changeWeight,
                    ),
                ] else if (changeWeight != null) ...[
                  if (totalWeight == 0)
                    Semantics(
                      liveRegion: true,
                      child: Text(strings.nobodyShares, style: type.caption),
                    ),
                  Wrap(
                    children: [
                      for (final participant in participants)
                        KitParticipantTotemChip(
                          key: ValueKey(participant.id),
                          participant: participant,
                          participantCount: participants.length,
                          totalWeight: totalWeight,
                          onWeightChanged: (weight) =>
                              changeWeight(participant.id, weight),
                        ),
                    ],
                  ),
                ],
                Wrap(
                  children: [
                    if (widget.onResetWeights case final reset?)
                      KitTextControl(strings.allParticipants, onTap: reset),
                    if (widget.onClearWeights case final clear?)
                      KitTextControl(strings.noneParticipants, onTap: clear),
                    if (widget.onAddParticipant case final add?)
                      KitTextControl(strings.addParticipant, onTap: add),
                  ],
                ),
              ] else if (widget.onAddParticipant case final add?)
                KitTextControl(
                  strings.addParticipant,
                  alignment: Alignment.centerLeft,
                  onTap: add,
                ),
              if (widget.onPayer case final select?)
                KitTextControl('${_payerLabel(strings)} ›', onTap: select),
              if (widget.onPocket case final choose?)
                KitTextControl(
                  '${strings.pocketSemantic(widget.amount.pocket.spokenUnit)} ›',
                  onTap: choose,
                ),
              if (widget.onPasteBolt11 case final paste?)
                KitTextControl(strings.pasteBolt11, onTap: paste),
              if (widget.rateLabel case final label?)
                Semantics(
                  liveRegion: true,
                  child: Text(label, style: type.caption),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: KitTextControl(strings.apply, primary: true, onTap: _back),
        ),
      ],
    );
  }

  Widget _splitRow(
    KitTypography type,
    KitStrings strings, {
    required KitSplitParticipant participant,
    required int totalWeight,
    required void Function(MemberId id, int weight)? changeWeight,
  }) {
    final included = participant.weight > 0;
    final share = _shareFor(participant, totalWeight);
    final percentage = widget.participantPercentageDigits?[participant.id];
    return DecoratedBox(
      key: ValueKey('kit-split-row-${participant.id}'),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: type.colors.hairline)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: switch (widget.splitMode) {
          KitSplitMode.equal => KitControl(
            label:
                '${participant.name}, ${included ? strings.included : strings.excluded}${share == null ? '' : ', ${share.spokenIn(context)}'}',
            toggled: included,
            alignment: Alignment.centerLeft,
            onTap: changeWeight == null
                ? null
                : () => changeWeight(
                    participant.id,
                    included ? 0 : participant.defaultWeight,
                  ),
            child: Row(
              children: [
                KitCheckIcon(boxed: true, checked: included),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    participant.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: type.style(
                      15,
                      weight: included ? 600 : 400,
                      color: included ? type.colors.ink : type.colors.secondary,
                    ),
                  ),
                ),
                if (share != null)
                  KitFormattedAmount(
                    amount: share,
                    style: type.style(
                      14,
                      weight: 600,
                      color: included ? type.colors.ink : type.colors.secondary,
                    ),
                  ),
              ],
            ),
          ),
          KitSplitMode.parts => Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      participant.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type.style(
                        15,
                        weight: included ? 600 : 400,
                        color: included
                            ? type.colors.ink
                            : type.colors.secondary,
                      ),
                    ),
                    if (share != null)
                      KitFormattedAmount(amount: share, style: type.caption),
                  ],
                ),
              ),
              KitTextControl(
                '−',
                label: strings.removeShareFrom(participant.name),
                onTap: changeWeight != null && participant.weight > 0
                    ? () => changeWeight(participant.id, participant.weight - 1)
                    : null,
              ),
              SizedBox(
                width: 36,
                child: Text(
                  '${participant.weight}×',
                  textAlign: TextAlign.center,
                  style: type.style(
                    14,
                    weight: 700,
                    color: included ? type.colors.ink : type.colors.secondary,
                  ),
                ),
              ),
              KitTextControl(
                '+',
                label: strings.addShareTo(participant.name),
                onTap: changeWeight != null
                    ? () => changeWeight(participant.id, participant.weight + 1)
                    : null,
              ),
            ],
          ),
          KitSplitMode.exactAmounts => Row(
            children: [
              Expanded(
                flex: 3,
                child: Text(
                  participant.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: type.body,
                ),
              ),
              const SizedBox(width: 8),
              if (widget.exactAmountControllers?[participant.id]
                  case final ctrl?)
                Expanded(
                  flex: 2,
                  child: KitTextInput(
                    controller: ctrl,
                    label: '0',
                    keyboardType: TextInputType.numberWithOptions(
                      decimal: _effectiveDecimals(widget.amount.pocket) > 0,
                    ),
                    onChanged: (v) =>
                        widget.onExactAmountChanged?.call(participant.id, v),
                  ),
                )
              else if (share != null)
                KitFormattedAmount(amount: share, style: type.style(14)),
            ],
          ),
          KitSplitMode.percentages => Row(
            children: [
              Expanded(
                flex: 3,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      participant.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type.body,
                    ),
                    if (share != null)
                      KitFormattedAmount(
                        amount: share,
                        style: type.caption,
                        prefix: percentage == null ? null : '$percentage % · ',
                        semanticPrefix: percentage == null
                            ? null
                            : strings.percentSemantic(percentage),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (widget.percentageControllers?[participant.id]
                  case final ctrl?)
                Expanded(
                  flex: 2,
                  child: KitTextInput(
                    controller: ctrl,
                    label: strings.percentageOf(participant.name),
                    placeholder: '0 %',
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (v) =>
                        widget.onPercentageChanged?.call(participant.id, v),
                  ),
                ),
            ],
          ),
        },
      ),
    );
  }

  List<Widget> _keys(
    KitTypography type,
    KitStrings strings,
    KitPocket pocket, {
    double height = 52,
  }) => [
    for (final row in [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
      [
        _effectiveDecimals(pocket) == 0 ? '000' : strings.decimalSeparator,
        '0',
        null,
      ],
    ])
      _keyRow(type, strings, row, height),
  ];

  Widget _keyRow(
    KitTypography type,
    KitStrings strings,
    List<String?> keys,
    double height,
  ) => SizedBox(
    height: height,
    child: Row(
      children: [
        for (final key in keys)
          Expanded(
            child: KitControl(
              label: switch (key) {
                null => strings.backspaceKey,
                ',' || '.' => strings.decimalKey,
                _ => key,
              },
              onTap: () {
                _keyboard.requestFocus();
                _type(key);
              },
              child: key == null
                  ? const KitBackspaceIcon()
                  : widget.mobile != null
                  ? Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          key,
                          maxLines: 1,
                          style: type.style(28, weight: 800),
                        ),
                      ),
                    )
                  : Text(key, style: type.style(28, weight: 600)),
            ),
          ),
      ],
    ),
  );
}
