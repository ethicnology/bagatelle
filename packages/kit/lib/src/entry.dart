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
  }) : assert(maxIntegerDigits > 0);

  final KitAmount amount;
  final TextEditingController titleController;
  final ExpenseKind kind;
  final ValueChanged<ExpenseKind> onKindChanged;
  final ValueChanged<String> onDigitsChanged;
  final VoidCallback onDismiss;
  final VoidCallback? onBack;
  final VoidCallback? onPocket;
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

  @override
  State<KitKineticKeypadSheet> createState() => _KitKineticKeypadSheetState();
}

enum _EntryPage { main, kind, options }

class _KitKineticKeypadSheetState extends State<KitKineticKeypadSheet> {
  _EntryPage _page = _EntryPage.main;
  final _keyboard = FocusNode(debugLabel: 'Expense amount');
  final _description = FocusNode(debugLabel: 'Expense description');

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

  void _type(String? key) {
    final raw = widget.amount.raw;
    final precision = widget.amount.pocket.decimals;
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
                      final content = _entry(type);
                      // Fixed three-chunk composition at resting phone sizes.
                      // When the OS keyboard or large system text takes the
                      // available space, allow the focused input to scroll.
                      final largeText =
                          MediaQuery.textScalerOf(context).scale(16) > 16 * 1.2;
                      if (inset > 0 ||
                          largeText ||
                          MediaQuery.sizeOf(context).height < 640) {
                        return SingleChildScrollView(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: constraints.hasBoundedHeight
                                  ? constraints.maxHeight
                                  : 0,
                            ),
                            child: content,
                          ),
                        );
                      }
                      return content;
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
        ? 'Nouvelle dépense'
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
              KitControl(
                label: 'Poche : ${pocket.spokenUnit}',
                onTap: widget.onPocket,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: pocket.isSats
                    ? const KitBitcoinGlyph(fontSize: 18)
                    : Text(pocket.code, style: type.style(13, weight: 700)),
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
              _keyRow(type, [pocket.decimals == 0 ? '000' : ',', '0', null]),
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

  Widget _options(KitTypography type) {
    final participants = widget.participants;
    final changeWeight = widget.onWeightChanged;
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
                  changeWeight != null &&
                  participants.isNotEmpty) ...[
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
                Wrap(
                  children: [
                    if (widget.onResetWeights case final reset?)
                      KitTextControl('Tous', onTap: reset),
                    if (widget.onClearWeights case final clear?)
                      KitTextControl('Aucun', onTap: clear),
                  ],
                ),
              ],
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
