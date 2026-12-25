import 'package:flutter/widgets.dart';
import 'package:primitives/primitives.dart';

import 'amount.dart';
import 'controls.dart';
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
          height: 74,
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Use a conservative width estimate for the mark; if the mark
              // would scale below 16sp, render the spoken unit as text instead.
              final painter = TextPainter(
                text: TextSpan(text: amount.plainText, style: type.amountHero),
                textDirection: Directionality.of(context),
                textScaler: MediaQuery.textScalerOf(context),
              )..layout();
              final belowMarkFloor = painter.width > constraints.maxWidth * 4;
              painter.dispose();
              return Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: KitFormattedAmount(
                    amount: amount,
                    style: belowMarkFloor
                        ? type.style(15, weight: 700)
                        : type.amountHero,
                  ),
                ),
              );
            },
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

/// One opaque sheet with controlled draft values. Navigation outside the
/// in-place kind picker is emitted as intents; do not stack modal routes.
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
    this.payer = 'toi',
    this.beneficiary,
    this.participants = const [],
    this.onWeightChanged,
    this.onResetWeights,
    this.onClearWeights,
    this.frozenEquivalent,
    this.rateLabel,
    this.provisionalOffline = false,
    this.submitLabel = 'Enregistrer',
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
  final VoidCallback? onSubmit;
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

class _KitKineticKeypadSheetState extends State<KitKineticKeypadSheet> {
  bool _pickingKind = false;

  String _kind(ExpenseKind kind) => switch (kind) {
    ExpenseKind.expense => 'Dépense',
    ExpenseKind.advance => 'Avance à un ami',
    ExpenseKind.refund => 'Remboursement reçu',
  };

  void _pickKind(bool open) => setState(() => _pickingKind = open);

  void _type(String key) {
    final raw = widget.amount.raw;
    final precision = widget.amount.pocket.decimals;
    if (key == '⌫') {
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
    return PopScope(
      canPop: !_pickingKind,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _pickingKind) _pickKind(false);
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
              child: _pickingKind
                  ? Column(
                      key: const ValueKey('kind-picker'),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        KitSheetHeader(
                          onDismiss: widget.onDismiss,
                          onBack: () => _pickKind(false),
                          title: 'Type de dépense',
                          grabberWidth: 18,
                        ),
                        for (final kind in ExpenseKind.values)
                          KitTextControl(
                            _kind(kind),
                            selected: widget.kind == kind,
                            onTap: () {
                              widget.onKindChanged(kind);
                              _pickKind(false);
                            },
                          ),
                      ],
                    )
                  : LayoutBuilder(
                      key: const ValueKey('entry'),
                      builder: (context, constraints) {
                        final content = _entry(type);
                        // Fixed three-chunk composition at resting phone sizes.
                        // When the OS keyboard or large system text takes the
                        // available space, allow the focused input to scroll.
                        final largeText =
                            MediaQuery.textScalerOf(context).scale(16) > 20;
                        if (inset > 0 ||
                            largeText ||
                            constraints.maxHeight < 720) {
                          return SingleChildScrollView(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                minHeight: constraints.maxHeight,
                              ),
                              child: content,
                            ),
                          );
                        }
                        return content;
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
    final totalWeight = widget.participants.fold<int>(
      0,
      (sum, p) => sum + p.weight,
    );
    final advance = widget.kind == ExpenseKind.advance;
    final split =
        !advance &&
        widget.participants.isNotEmpty &&
        widget.onWeightChanged != null;
    final canSubmit =
        (!split || totalWeight > 0) && (!advance || widget.beneficiary != null);
    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KitSheetHeader(
          key: const ValueKey('kit-entry-navigation'),
          grabberWidth: 18,
          onDismiss: widget.onDismiss,
          onBack: widget.onBack ?? widget.onDismiss,
          contents: Row(
            children: [
              Expanded(
                flex: 3,
                child: KitTextControl(
                  '${_kind(widget.kind)} ▾',
                  label: 'Type de dépense : ${_kind(widget.kind)}',
                  size: 14,
                  onTap: () => _pickKind(true),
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
              Expanded(
                flex: 2,
                child: KitTextControl(
                  'Coller BOLT11',
                  size: 12,
                  onTap: widget.onPasteBolt11,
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
              KitKineticAmount(
                amount: widget.amount,
                frozenEquivalent: widget.frozenEquivalent,
                rateLabel: widget.rateLabel,
                provisionalOffline: widget.provisionalOffline,
              ),
              Row(
                children: [
                  Expanded(
                    child: KitTextInput(
                      controller: widget.titleController,
                      label: 'C’était quoi ?',
                    ),
                  ),
                  Expanded(
                    child: KitTextControl(switch (widget.kind) {
                      ExpenseKind.expense => 'Payé par ${widget.payer} ›',
                      ExpenseKind.refund => 'Reçu par ${widget.payer} ›',
                      ExpenseKind.advance => 'De ${widget.payer} ›',
                    }, onTap: widget.onPayer),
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
              if (split) ...[
                if (totalWeight == 0)
                  Semantics(
                    liveRegion: true,
                    child: Text('Personne ne partage', style: type.caption),
                  ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  primary: false,
                  child: Row(
                    children: [
                      for (final participant in widget.participants)
                        KitParticipantTotemChip(
                          key: ValueKey(participant.id),
                          participant: participant,
                          participantCount: widget.participants.length,
                          totalWeight: totalWeight,
                          onWeightChanged: (weight) =>
                              widget.onWeightChanged!(participant.id, weight),
                        ),
                      if (widget.onResetWeights case final reset?)
                        KitTextControl('Tous', onTap: reset, size: 13),
                      if (widget.onClearWeights case final clear?)
                        KitTextControl('Aucun', onTap: clear, size: 13),
                    ],
                  ),
                ),
              ],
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
              _keyRow(type, [pocket.decimals == 0 ? '000' : ',', '0', '⌫']),
              const SizedBox(height: 8),
              SizedBox(
                height: 54,
                child: KitTextControl(
                  widget.submitLabel,
                  onTap: canSubmit ? widget.onSubmit : null,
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

  Widget _keyRow(KitTypography type, List<String> keys) => SizedBox(
    height: 52,
    child: Row(
      children: [
        for (var i = 0; i < keys.length; i++)
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: type.colors.hairline),
                  right: i == keys.length - 1
                      ? BorderSide.none
                      : BorderSide(color: type.colors.hairline),
                ),
              ),
              child: KitControl(
                label: switch (keys[i]) {
                  '⌫' => 'Effacer',
                  ',' => 'Virgule',
                  _ => keys[i],
                },
                onTap: () => _type(keys[i]),
                scaleOnPress: true,
                child: Text(keys[i], style: type.style(28, weight: 600)),
              ),
            ),
          ),
      ],
    ),
  );
}
