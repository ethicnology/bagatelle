import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:primitives/primitives.dart';

import 'amount.dart';
import 'controls.dart';
import 'icons.dart';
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
          Text('Taux provisoire hors-ligne', style: type.caption)
        else if (frozenEquivalent case final equivalent?)
          KitFormattedAmount(
            amount: equivalent,
            prefix: '≈ ',
            semanticPrefix: 'Cours figé, environ',
            style: type.style(16, color: type.colors.secondary),
          ),
        if (rateLabel case final label?)
          Text(label, style: type.caption, textAlign: TextAlign.center),
      ],
    );
  }
}

/// Split allocation mode inside [KitKineticKeypadSheet].
enum KitSplitMode {
  equal('Équitablement'),
  parts('En parts'),
  exactAmounts('Montants'),
  percentages('%');

  const KitSplitMode(this.label);
  final String label;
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
    this.payer = 'toi',
    this.beneficiary,
    this.participants = const [],
    this.onWeightChanged,
    this.onResetWeights,
    this.onClearWeights,
    this.frozenEquivalent,
    this.rateLabel,
    this.provisionalOffline = false,
    this.submitLabel = 'Ajouter',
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
  final String payer;
  final String? beneficiary;
  final List<KitSplitParticipant> participants;
  final void Function(MemberId id, int weight)? onWeightChanged;
  final VoidCallback? onResetWeights;
  final VoidCallback? onClearWeights;
  final KitAmount? frozenEquivalent;
  final String? rateLabel;
  final bool provisionalOffline;
  final String submitLabel;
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

  @override
  State<KitKineticKeypadSheet> createState() => _KitKineticKeypadSheetState();
}

enum _EntryPage { main, kind, options }

class _KitKineticKeypadSheetState extends State<KitKineticKeypadSheet> {
  _EntryPage _page = _EntryPage.main;
  final _keyboard = FocusNode(debugLabel: 'Expense amount');
  final _description = FocusNode(debugLabel: 'Expense description');
  final _descriptionKey = const ValueKey('kit-entry-description');

  bool _triedSubmit = false;

  String? get _validation {
    if (!widget.amount.hasPositiveAmount) {
      return 'Saisis un montant supérieur à 0';
    }
    if (widget.kind == ExpenseKind.advance) {
      if (widget.beneficiary == null) return 'Choisis un destinataire';
    } else if (widget.onWeightChanged != null &&
        !widget.participants.any((participant) => participant.weight > 0)) {
      return 'Choisis au moins un participant';
    }
    return widget.submitError;
  }

  FutureOr<void> _submit() {
    if (widget.busy) return null;
    if (_validation != null) {
      setState(() => _triedSubmit = true);
      return null;
    }
    if (_triedSubmit) setState(() => _triedSubmit = false);
    return widget.onSubmit?.call();
  }

  @override
  void dispose() {
    _description.dispose();
    _keyboard.dispose();
    super.dispose();
  }

  String _kind(ExpenseKind kind) => switch (kind) {
    ExpenseKind.expense => 'Dépense',
    ExpenseKind.advance => 'Avance à un ami',
    ExpenseKind.refund => 'Remboursement reçu',
  };

  void _show(_EntryPage page) {
    _keyboard.requestFocus();
    setState(() => _page = page);
  }

  void _back() => _show(_EntryPage.main);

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
    _type(character == '.' ? ',' : character);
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
    if (key == ',') {
      if (precision > 0 && !raw.contains(',')) {
        widget.onDigitsChanged('${raw.isEmpty ? '0' : raw},');
      }
      return;
    }
    final next = (raw + key).replaceFirst(RegExp(r'^0+(?=\d)'), '');
    final parts = next.split(',');
    if (parts.first.length > widget.maxIntegerDigits ||
        (parts.length > 1 && parts.last.length > precision)) {
      return;
    }
    widget.onDigitsChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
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
                        title: 'Type de dépense',
                      ),
                      for (final kind in ExpenseKind.values)
                        KitTextControl(
                          _kind(kind),
                          selected: widget.kind == kind,
                          onTap: () {
                            widget.onKindChanged(kind);
                            _back();
                          },
                        ),
                    ],
                  ),
                  _EntryPage.options => _options(type),
                  _EntryPage.main => LayoutBuilder(
                    key: const ValueKey('entry'),
                    builder: (context, constraints) {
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
                          child: _entry(type),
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

  Widget _entry(KitTypography type) {
    final pocket = widget.amount.pocket;
    final advance = widget.kind == ExpenseKind.advance;
    final included = widget.participants.where((p) => p.weight > 0).length;
    final splitSummary = switch (included) {
      0 when widget.participants.isNotEmpty => 'Pour personne',
      _ when included == widget.participants.length => 'Pour tous',
      _ => 'Pour $included sur ${widget.participants.length}',
    };
    final entryTitle = widget.kind == ExpenseKind.expense
        ? (widget.isEditing ? 'Modifier la dépense' : 'Nouvelle dépense')
        : _kind(widget.kind);
    final optionsLabel = advance
        ? '${_payerLabel()} ›'
        : '${_payerLabel()} · $splitSummary ›';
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
                  label: 'Type de dépense : ${_kind(widget.kind)}',
                  size: 14,
                  trailing: const KitChevronIcon(),
                  onTap: () => _show(_EntryPage.kind),
                ),
              ),
              if (widget.dateLabel != null || widget.onPickDate != null)
                KitTextControl(
                  widget.dateLabel ?? "Aujourd'hui",
                  label: 'Date : ${widget.dateLabel ?? "Aujourd'hui"}',
                  size: 13,
                  onTap: widget.onPickDate,
                ),
              if (pocket.isSats && widget.onToggleBitcoinUnit != null)
                KitControl(
                  label: KitTheme.bitcoinUnitOf(context) == BitcoinUnit.sats
                      ? 'Basculer en BTC'
                      : 'Basculer en sats',
                  onTap: widget.onToggleBitcoinUnit,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    KitTheme.bitcoinUnitOf(context) == BitcoinUnit.sats
                        ? 'BTC'
                        : 'sats',
                    style: type.style(12, weight: 700, color: type.colors.secondary),
                  ),
                ),
              KitControl(
                label: 'Poche : ${pocket.isSats ? (KitTheme.bitcoinUnitOf(context) == BitcoinUnit.btc ? 'BTC' : 'sats') : pocket.spokenUnit}',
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
                      ? 'Montant en sats — toucher pour basculer en BTC'
                      : 'Montant en BTC — toucher pour basculer en sats',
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
                      label: 'C’était quoi ?',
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
                      ? 'À qui ? ›'
                      : 'À ${widget.beneficiary} ›',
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
              _keyRow(type, ['1', '2', '3']),
              _keyRow(type, ['4', '5', '6']),
              _keyRow(type, ['7', '8', '9']),
              _keyRow(type, [_effectiveDecimals(pocket) == 0 ? '000' : ',', '0', null]),
              const SizedBox(height: 8),
              if (_triedSubmit && _validation != null)
                Semantics(liveRegion: true, child: Text(_validation!)),
              SizedBox(
                height: 54,
                child: KitTextControl(
                  widget.submitLabel,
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

  String _payerLabel() => switch (widget.kind) {
    ExpenseKind.expense => 'Payé par ${widget.payer}',
    ExpenseKind.refund => 'Reçu par ${widget.payer}',
    ExpenseKind.advance => 'De ${widget.payer}',
  };

  BigInt _parseDraftUnits(KitAmount amount) {
    final decimals = _effectiveDecimals(amount.pocket);
    final clean = amount.raw.replaceAll(RegExp(r'[^0-9,]'), '');
    if (clean.isEmpty) return BigInt.zero;
    final parts = clean.split(',');
    final whole = BigInt.tryParse(parts.first) ?? BigInt.zero;
    final scale = BigInt.from(10).pow(decimals);
    if (decimals == 0 || parts.length == 1) return whole * scale;
    final fracStr = parts[1]
        .padRight(decimals, '0')
        .substring(0, decimals);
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
    final share = (total * BigInt.from(participant.weight)) ~/
        BigInt.from(totalWeight);
    return KitAmount(share, widget.amount.pocket);
  }

  Widget _options(KitTypography type) {
    final participants = widget.participants;
    final changeWeight = widget.onWeightChanged;
    final changeMode = widget.onSplitModeChanged;
    final totalWeight = participants.fold<int>(0, (sum, p) => sum + p.weight);
    return Column(
      key: const ValueKey('options'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KitSheetHeader(
          title: 'Options & Répartition',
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
                            mode.label,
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
                            Text(
                              'Reste à répartir : ',
                              style: type.style(
                                13,
                                weight: 700,
                                color: widget.remainingIsZero == false
                                    ? KitColors.coral
                                    : type.colors.secondary,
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
                          widget.totalPercentageLabel ?? 'Total : 100 %',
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
                      child: Text('Personne ne partage', style: type.caption),
                    ),
                  for (final participant in participants)
                    _splitRow(
                      type,
                      participant: participant,
                      totalWeight: totalWeight,
                      changeWeight: changeWeight,
                    ),
                ] else if (changeWeight != null) ...[
                  if (totalWeight == 0)
                    Semantics(
                      liveRegion: true,
                      child: Text('Personne ne partage', style: type.caption),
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
                      KitTextControl('Tous', onTap: reset),
                    if (widget.onClearWeights case final clear?)
                      KitTextControl('Aucun', onTap: clear),
                    if (widget.onAddParticipant case final add?)
                      KitTextControl('+ Ajouter un participant', onTap: add),
                  ],
                ),
              ] else if (widget.onAddParticipant case final add?)
                KitTextControl(
                  '+ Ajouter un participant',
                  alignment: Alignment.centerLeft,
                  onTap: add,
                ),
              if (widget.onPayer case final select?)
                KitTextControl('${_payerLabel()} ›', onTap: select),
              if (widget.onPocket case final choose?)
                KitTextControl(
                  'Poche : ${widget.amount.pocket.spokenUnit} ›',
                  onTap: choose,
                ),
              if (widget.onPasteBolt11 case final paste?)
                KitTextControl('Coller BOLT11', onTap: paste),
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
          child: KitTextControl('Appliquer', primary: true, onTap: _back),
        ),
      ],
    );
  }

  Widget _splitRow(
    KitTypography type, {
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
                '${participant.name}, ${included ? 'inclus' : 'exclu'}${share == null ? '' : ', ${share.spoken}'}',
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
                      KitFormattedAmount(
                        amount: share,
                        style: type.caption,
                      ),
                  ],
                ),
              ),
              KitTextControl(
                '−',
                label: 'Retirer une part à ${participant.name}',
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
                label: 'Ajouter une part à ${participant.name}',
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
                      decimal: widget.amount.pocket.decimals > 0,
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
                            : '$percentage pour cent,',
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
                    label: 'Pourcentage de ${participant.name}',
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

  Widget _keyRow(KitTypography type, List<String?> keys) => SizedBox(
    height: 52,
    child: Row(
      children: [
        for (final key in keys)
          Expanded(
            child: KitControl(
              label: switch (key) {
                null => 'Effacer',
                ',' => 'Virgule',
                _ => key,
              },
              onTap: () {
                _keyboard.requestFocus();
                _type(key);
              },
              child: key == null
                  ? const KitBackspaceIcon()
                  : Text(key, style: type.style(28, weight: 600)),
            ),
          ),
      ],
    ),
  );
}
