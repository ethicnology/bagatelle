import 'package:flutter/semantics.dart' show SemanticsRole;
import 'package:flutter/widgets.dart';

import 'amount.dart';
import 'controls.dart';
import 'theme.dart';

/// Feature code provides the notification and recording actions separately.
class KitSettlementActionCard extends StatelessWidget {
  const KitSettlementActionCard({
    super.key,
    required this.from,
    required this.to,
    required this.amount,
    this.onRequest,
    this.onRecord,
    this.onReminder,
    this.requestStatus,
  });

  final String from;
  final String to;
  final KitAmount amount;
  final VoidCallback? onRequest;
  final VoidCallback? onRecord;
  final VoidCallback? onReminder;
  final String? requestStatus;

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: type.colors.hairline)),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('$from → $to ·', style: type.body),
                KitFormattedAmount(amount: amount),
              ],
            ),
            if (requestStatus case final status?)
              Semantics(
                liveRegion: true,
                child: Text(status, style: type.caption),
              ),
            Wrap(
              spacing: 4,
              children: [
                if (onRequest case final request?)
                  KitTextControl('Demander', onTap: request),
                if (onRecord case final record?)
                  KitTextControl('Marquer réglé', onTap: record),
                if (onReminder case final reminder?)
                  KitTextControl(
                    'Copier / partager un rappel',
                    onTap: reminder,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

@immutable
final class KitBreakdownLine {
  const KitBreakdownLine(this.label, this.amount);
  final String label;
  final KitAmount amount;
}

class KitWhyAmountSheet extends StatelessWidget {
  const KitWhyAmountSheet({
    super.key,
    required this.member,
    required this.balance,
    required this.lines,
    required this.onDismiss,
    this.onBack,
    this.note,
  });

  final String member;
  final KitAmount balance;
  final List<KitBreakdownLine> lines;
  final VoidCallback onDismiss;
  final VoidCallback? onBack;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    return ColoredBox(
      color: type.colors.field,
      child: SafeArea(
        child: Column(
          children: [
            KitSheetHeader(
              title: 'Pourquoi ce montant ?',
              onDismiss: onDismiss,
              onBack: onBack ?? onDismiss,
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text(
                    member,
                    style: type.style(18, weight: 700),
                    textAlign: TextAlign.center,
                  ),
                  Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: KitFormattedAmount(
                        amount: balance,
                        style: type.amountLarge,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  for (final line in lines)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: type.colors.hairline),
                        ),
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Row(
                          children: [
                            Expanded(child: Text(line.label, style: type.body)),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: KitFormattedAmount(amount: line.amount),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (note case final note?) ...[
                    const SizedBox(height: 12),
                    Text(note, style: type.caption),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum KitEvidenceKind { lightning, onChainReference, externalReference }

/// Unverified user input. The feature decides what to accept, persist, or share.
@immutable
final class KitEvidenceInput {
  const KitEvidenceInput({
    required this.kind,
    required this.text,
    this.shareTxid = false,
  });

  final KitEvidenceKind kind;
  final String text;
  final bool shareTxid;
}

class KitSettlementRecordSheet extends StatefulWidget {
  const KitSettlementRecordSheet({
    super.key,
    required this.transfer,
    required this.amount,
    required this.onDismiss,
    required this.onRecord,
    this.onBack,
    this.onUseBitcoin,
    this.useBitcoin = false,
    this.nowQuote,
    this.amountController,
    this.onAmountChanged,
    this.recordStatus,
    this.onEvidenceChanged,
    this.canRecord = true,
    this.recordLabel = 'Marquer réglé',
  });

  final String transfer;
  final KitAmount amount;
  final VoidCallback onDismiss;
  final VoidCallback? onBack;
  final ValueChanged<KitEvidenceInput?> onRecord;
  final ValueChanged<bool>? onUseBitcoin;
  final bool useBitcoin;
  final String? nowQuote;
  final TextEditingController? amountController;
  final ValueChanged<String>? onAmountChanged;
  final String? recordStatus;
  final ValueChanged<KitEvidenceInput?>? onEvidenceChanged;
  final bool canRecord;
  final String recordLabel;

  @override
  State<KitSettlementRecordSheet> createState() =>
      _KitSettlementRecordSheetState();
}

class _KitSettlementRecordSheetState extends State<KitSettlementRecordSheet> {
  final _evidence = TextEditingController();
  bool _showEvidence = false;
  bool _shareTxid = false;
  KitEvidenceKind? _kind;

  @override
  void dispose() {
    _evidence.dispose();
    super.dispose();
  }

  KitEvidenceInput? _input() {
    final text = _evidence.text.trim();
    final kind = _kind;
    return text.isEmpty || kind == null
        ? null
        : KitEvidenceInput(
            kind: kind,
            text: text,
            shareTxid: kind == KitEvidenceKind.onChainReference && _shareTxid,
          );
  }

  void _record() => widget.onRecord(_input());

  void _changed() => widget.onEvidenceChanged?.call(_input());

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final inset = MediaQuery.maybeOf(context)?.viewInsets.bottom ?? 0;
    return ColoredBox(
      color: type.colors.field,
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.only(bottom: inset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KitSheetHeader(
                title: 'Marquer réglé',
                onDismiss: widget.onDismiss,
                onBack: widget.onBack,
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Text(
                      widget.transfer,
                      style: type.style(18, weight: 700),
                      textAlign: TextAlign.center,
                    ),
                    Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: KitFormattedAmount(
                          amount: widget.amount,
                          style: type.amountLarge,
                        ),
                      ),
                    ),
                    if (widget.amountController case final controller?)
                      KitTextInput(
                        controller: controller,
                        label: 'Montant déjà réglé',
                        keyboardType: TextInputType.numberWithOptions(
                          decimal: widget.amount.pocket.decimals > 0,
                        ),
                        onChanged: widget.onAmountChanged,
                      ),
                    if (widget.onUseBitcoin case final choose?)
                      Wrap(
                        alignment: WrapAlignment.center,
                        children: [
                          KitTextControl(
                            'En ${widget.amount.pocket.code}',
                            onTap: () => choose(false),
                            selected: !widget.useBitcoin,
                          ),
                          KitTextControl(
                            'En sats · T_now',
                            onTap: () => choose(true),
                            selected: widget.useBitcoin,
                          ),
                        ],
                      ),
                    if (widget.useBitcoin && widget.nowQuote != null)
                      Text(
                        widget.nowQuote!,
                        style: type.caption,
                        textAlign: TextAlign.center,
                      ),
                    if (widget.recordStatus case final status?)
                      Semantics(
                        liveRegion: true,
                        child: Text(status, style: type.body),
                      ),
                    KitTextControl(
                      _showEvidence
                          ? 'Joindre une preuve ▴'
                          : 'Joindre une preuve ▾',
                      toggled: _showEvidence,
                      onTap: () =>
                          setState(() => _showEvidence = !_showEvidence),
                    ),
                    if (_showEvidence) ...[
                      Wrap(
                        children: [
                          _choice(
                            KitEvidenceKind.lightning,
                            'Facture BOLT11 / Preimage',
                          ),
                          _choice(
                            KitEvidenceKind.onChainReference,
                            'Réf. on-chain txid:vout',
                          ),
                          _choice(
                            KitEvidenceKind.externalReference,
                            'Réf. externe',
                          ),
                        ],
                      ),
                      if (_kind != null)
                        KitTextInput(
                          controller: _evidence,
                          label: 'Preuve ou référence (facultative)',
                          onChanged: (_) => _changed(),
                        ),
                      if (_kind == KitEvidenceKind.onChainReference)
                        KitControl(
                          label: 'Partager txid avec le groupe',
                          role: SemanticsRole.none,
                          toggled: _shareTxid,
                          onTap: () {
                            setState(() => _shareTxid = !_shareTxid);
                            _changed();
                          },
                          child: Text(
                            '${_shareTxid ? '☑' : '□'} Partager txid avec le groupe',
                            style: type.body,
                          ),
                        ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: KitTextControl(
                  widget.recordLabel,
                  primary: true,
                  onTap: widget.canRecord ? _record : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _choice(KitEvidenceKind kind, String label) => KitTextControl(
    label,
    selected: _kind == kind,
    onTap: () {
      if (_kind != kind) {
        setState(() {
          _kind = kind;
          _shareTxid = false;
          _evidence.clear();
        });
        _changed();
      }
    },
  );
}
