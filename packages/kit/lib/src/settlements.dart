import 'package:flutter/semantics.dart' show SemanticsRole;
import 'package:flutter/widgets.dart';
import 'package:primitives/primitives.dart';

import 'amount.dart';
import 'controls.dart';
import 'icons.dart';
import 'theme.dart';

String _recordLabel(bool? viewerIsPayer) => switch (viewerIsPayer) {
  true => "J'ai payé",
  false => "J'ai reçu",
  null => "J'ai réglé",
};

/// Feature code provides the notification and recording actions separately.
class KitSettlementActionCard extends StatelessWidget {
  const KitSettlementActionCard({
    super.key,
    required this.from,
    required this.to,
    required this.amount,
    this.onQuickMarkPaid,
    this.quickMarkPaidLabel = 'Marquer comme payé',
    this.onRequest,
    this.onRecord,
    this.onReminder,
    this.requestRemaining,
    this.viewerIsPayer,
    String? recordLabel,
  }) : _customRecordLabel = recordLabel;

  final String from;
  final String to;
  final KitAmount amount;
  final VoidCallback? onQuickMarkPaid;
  final String quickMarkPaidLabel;
  final VoidCallback? onRequest;
  final VoidCallback? onRecord;
  final VoidCallback? onReminder;
  final KitAmount? requestRemaining;
  final bool? viewerIsPayer;
  final String? _customRecordLabel;
  String get recordLabel => _customRecordLabel ?? _recordLabel(viewerIsPayer);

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
            if (requestRemaining case final remaining?)
              Semantics(
                liveRegion: true,
                child: KitFormattedAmount(
                  amount: remaining,
                  prefix: 'Demande ouverte · ',
                  style: type.caption,
                ),
              ),
            Wrap(
              spacing: 4,
              children: [
                if (onQuickMarkPaid case final quick?)
                  KitTextControl(
                    quickMarkPaidLabel,
                    primary: true,
                    onTap: quick,
                  ),
                if (onRequest case final request?)
                  KitTextControl('Demander', onTap: request),
                if (onRecord case final record?)
                  KitTextControl(
                    onQuickMarkPaid != null ? 'Détails / Bitcoin' : recordLabel,
                    onTap: record,
                  ),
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
              onBack: onBack,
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
                    child: KitFormattedAmount(
                      amount: balance,
                      style: type.amountLarge,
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
                              child: KitFormattedAmount(amount: line.amount),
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
    this.onToggleBitcoinUnit,
    this.useBitcoin = false,
    this.nowQuote,
    this.amountController,
    this.onAmountChanged,
    this.recordStatus,
    this.onEvidenceChanged,
    this.canRecord = true,
    this.recordError = 'Vérifie le montant et la preuve.',
    this.busy = false,
    this.viewerIsPayer,
    this.expectedPaymentHashHex,
    this.remainingDue,
    this.overpayment,
    this.overpaymentConfirmed = false,
    this.onOverpaymentConfirmedChanged,
    String? recordLabel,
  }) : _customRecordLabel = recordLabel;

  final String transfer;
  final KitAmount amount;
  final VoidCallback onDismiss;
  final VoidCallback? onBack;
  final ValueChanged<KitEvidenceInput?> onRecord;
  final ValueChanged<bool>? onUseBitcoin;
  final VoidCallback? onToggleBitcoinUnit;
  final bool useBitcoin;
  final KitAmount? nowQuote;
  final TextEditingController? amountController;
  final ValueChanged<String>? onAmountChanged;
  final String? recordStatus;
  final ValueChanged<KitEvidenceInput?>? onEvidenceChanged;
  final bool canRecord;
  final String recordError;
  final bool busy;
  final bool? viewerIsPayer;

  /// Payment hash already associated with this transfer by the feature.
  /// A matching input can be identified in the UI, but the feature remains
  /// responsible for validating and persisting all submitted evidence.
  final String? expectedPaymentHashHex;
  final KitAmount? remainingDue;
  final KitAmount? overpayment;
  final bool overpaymentConfirmed;
  final ValueChanged<bool>? onOverpaymentConfirmedChanged;
  final String? _customRecordLabel;
  String get recordLabel => _customRecordLabel ?? _recordLabel(viewerIsPayer);

  @override
  State<KitSettlementRecordSheet> createState() =>
      _KitSettlementRecordSheetState();
}

enum _HexEvidence { preimage, paymentHash, txid }

class _KitSettlementRecordSheetState extends State<KitSettlementRecordSheet> {
  static final _hex = RegExp(r'^[0-9a-f]{64}$', caseSensitive: false);
  static final _outpoint = RegExp(
    r'^[0-9a-f]{64}:[0-9]+$',
    caseSensitive: false,
  );
  static final _invoice = RegExp(
    r'^(?:lightning:)?ln(?:bc|tb|bcrt|sb)[0-9a-z]+(?:\s+[0-9a-f]{64})?$',
    caseSensitive: false,
  );
  static final _hashAndPreimage = RegExp(
    r'^[0-9a-f]{64}\s+[0-9a-f]{64}$',
    caseSensitive: false,
  );

  final _evidence = TextEditingController();
  late bool _showBitcoinOptions =
      widget.amount.pocket.isSats || widget.useBitcoin;
  bool _showEvidence = false;
  bool _shareTxid = false;
  bool _triedRecord = false;
  _HexEvidence? _hexChoice;

  @override
  void dispose() {
    _evidence.dispose();
    super.dispose();
  }

  String get _text => _evidence.text.trim();

  String? _matchingHash(String text) {
    final expected = widget.expectedPaymentHashHex?.toLowerCase();
    if (expected == null || !_hex.hasMatch(text) || !_hex.hasMatch(expected)) {
      return null;
    }
    final bytes = decodeLowerHex(text.toLowerCase(), length: 32);
    return Bytes32.sha256(bytes).toHex() == expected ? expected : null;
  }

  KitEvidenceInput? _input(String? matchingHash) {
    final text = _text;
    if (text.isEmpty) return null;
    if (matchingHash != null) {
      return KitEvidenceInput(
        kind: KitEvidenceKind.lightning,
        text: '$matchingHash ${text.toLowerCase()}',
      );
    }
    if (_outpoint.hasMatch(text) ||
        (_hex.hasMatch(text) && _hexChoice == _HexEvidence.txid)) {
      return KitEvidenceInput(
        kind: KitEvidenceKind.onChainReference,
        text: text,
        shareTxid: _shareTxid,
      );
    }
    if (_invoice.hasMatch(text) ||
        _hashAndPreimage.hasMatch(text) ||
        (_hex.hasMatch(text) && _hexChoice == _HexEvidence.paymentHash)) {
      return KitEvidenceInput(
        kind: KitEvidenceKind.lightning,
        text: text.replaceFirst(
          RegExp(r'^lightning:', caseSensitive: false),
          '',
        ),
      );
    }
    // A bare preimage without the payment hash cannot be submitted under the
    // existing contract: the feature would interpret it as a payment hash.
    if (_hex.hasMatch(text)) return null;
    return KitEvidenceInput(
      kind: KitEvidenceKind.externalReference,
      text: text,
    );
  }

  void _changed() =>
      widget.onEvidenceChanged?.call(_input(_matchingHash(_text)));

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final inset = MediaQuery.maybeOf(context)?.viewInsets.bottom ?? 0;
    final matchingHash = _matchingHash(_text);
    final input = _input(matchingHash);
    final validation = !widget.amount.hasPositiveAmount
        ? 'Saisis un montant supérieur à 0'
        : widget.overpayment != null && !widget.overpaymentConfirmed
        ? 'Confirme le sur-paiement avant d’enregistrer.'
        : _text.isNotEmpty && input == null
        ? 'Choisis un type de preuve valide.'
        : !widget.canRecord
        ? widget.recordError
        : null;
    return ColoredBox(
      color: type.colors.field,
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.only(bottom: inset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KitSheetHeader(
                title: widget.recordLabel,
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
                      child: widget.amount.pocket.isSats &&
                              widget.onToggleBitcoinUnit != null
                          ? KitControl(
                              label: KitTheme.bitcoinUnitOf(context) ==
                                      BitcoinUnit.sats
                                  ? 'Basculer en BTC'
                                  : 'Basculer en sats',
                              onTap: widget.onToggleBitcoinUnit,
                              child: KitFormattedAmount(
                                amount: widget.amount,
                                style: type.amountLarge,
                              ),
                            )
                          : KitFormattedAmount(
                              amount: widget.amount,
                              style: type.amountLarge,
                            ),
                    ),
                    if (widget.amount.pocket.isSats &&
                        widget.onToggleBitcoinUnit != null)
                      Center(
                        child: KitTextControl(
                          KitTheme.bitcoinUnitOf(context) == BitcoinUnit.sats
                              ? 'Afficher en BTC'
                              : 'Afficher en sats',
                          size: 13,
                          onTap: widget.onToggleBitcoinUnit,
                        ),
                      ),
                    if (widget.amountController case final controller?)
                      KitTextInput(
                        controller: controller,
                        label: 'Montant déjà réglé',
                        keyboardType: TextInputType.numberWithOptions(
                          decimal: widget.amount.pocket.decimals > 0 ||
                              (widget.amount.pocket.isSats &&
                                  KitTheme.bitcoinUnitOf(context) ==
                                      BitcoinUnit.btc),
                        ),
                        onChanged: widget.onAmountChanged,
                      ),
                    if (widget.remainingDue case final remaining?)
                      Semantics(
                        liveRegion: true,
                        child: KitFormattedAmount(
                          amount: remaining,
                          prefix: 'Reste dû : ',
                          style: type.caption,
                        ),
                      ),
                    if (widget.overpayment case final overpayment?) ...[
                      const SizedBox(height: 8),
                      Semantics(
                        liveRegion: true,
                        child: KitFormattedAmount(
                          amount: overpayment,
                          prefix: 'Sur-paiement de ',
                          suffix: ' (inversera la dette)',
                          style: type.style(
                            14,
                            weight: 600,
                            color: KitColors.coral,
                          ),
                        ),
                      ),
                      KitControl(
                        label: 'Confirmer ce sur-paiement',
                        role: SemanticsRole.none,
                        toggled: widget.overpaymentConfirmed,
                        onTap:
                            widget.busy ||
                                widget.onOverpaymentConfirmedChanged == null
                            ? null
                            : () => widget.onOverpaymentConfirmedChanged!(
                                !widget.overpaymentConfirmed,
                              ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            KitCheckIcon(
                              boxed: true,
                              checked: widget.overpaymentConfirmed,
                              color: KitColors.coral,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                'Confirmer ce sur-paiement',
                                style: type.body,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (widget.recordStatus case final status?)
                      Semantics(
                        liveRegion: true,
                        child: Text(status, style: type.body),
                      ),
                    KitTextControl(
                      'Options Bitcoin & Preuve (optionnel)',
                      trailing: KitChevronIcon(up: _showBitcoinOptions),
                      toggled: _showBitcoinOptions,
                      size: 14,
                      onTap: () => setState(
                        () => _showBitcoinOptions = !_showBitcoinOptions,
                      ),
                    ),
                    if (_showBitcoinOptions) ...[
                      if (widget.onUseBitcoin case final choose?)
                        Wrap(
                          alignment: WrapAlignment.center,
                          children: [
                            KitTextControl(
                              'En ${widget.amount.pocket.code}',
                              onTap: widget.busy ? null : () => choose(false),
                              selected: !widget.useBitcoin,
                            ),
                            KitTextControl(
                              'En sats · Au cours actuel',
                              onTap: widget.busy ? null : () => choose(true),
                              selected: widget.useBitcoin,
                            ),
                          ],
                        ),
                      if (widget.useBitcoin)
                        Center(
                          child: switch (widget.nowQuote) {
                            final quote? => KitFormattedAmount(
                              amount: quote,
                              suffix: ' · T_now',
                              style: type.caption,
                            ),
                            null => Text(
                              'Recherche du taux actuel…',
                              style: type.caption,
                              textAlign: TextAlign.center,
                            ),
                          },
                        ),
                      KitTextControl(
                        !_showEvidence && _text.isNotEmpty && input == null
                            ? 'Preuve à préciser'
                            : 'Joindre une preuve',
                        trailing: KitChevronIcon(up: _showEvidence),
                        toggled: _showEvidence,
                        onTap: () =>
                            setState(() => _showEvidence = !_showEvidence),
                      ),
                      if (_showEvidence) ...[
                        KitTextInput(
                          controller: _evidence,
                          label: 'Preuve (optionnelle)',
                          onChanged: (_) {
                            setState(() {
                              _hexChoice = null;
                              _shareTxid = false;
                            });
                            _changed();
                          },
                        ),
                        if (matchingHash != null)
                          Semantics(
                            liveRegion: true,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    'Préimage vérifiée',
                                    style: type.caption.copyWith(
                                      color: type.colors.proven,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                KitCheckIcon(color: type.colors.proven),
                              ],
                            ),
                          )
                        else if (_hex.hasMatch(_text)) ...[
                          Wrap(
                            spacing: 12,
                            children: [
                              _choice(_HexEvidence.preimage, 'Préimage'),
                              _choice(
                                _HexEvidence.paymentHash,
                                'Hash de paiement',
                              ),
                              _choice(_HexEvidence.txid, 'Txid'),
                            ],
                          ),
                          if (_hexChoice == _HexEvidence.preimage)
                            Text(
                              'Saisissez la facture ou le hash de paiement, puis la préimage.',
                              style: type.caption,
                            ),
                        ],
                        if (input?.kind == KitEvidenceKind.onChainReference)
                          KitControl(
                            label: 'Partager txid avec le groupe',
                            role: SemanticsRole.none,
                            toggled: _shareTxid,
                            onTap: () {
                              setState(() => _shareTxid = !_shareTxid);
                              _changed();
                            },
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                KitCheckIcon(boxed: true, checked: _shareTxid),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    'Partager txid avec le groupe',
                                    style: type.body,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_triedRecord && validation != null && !widget.busy)
                      Semantics(liveRegion: true, child: Text(validation)),
                    KitTextControl(
                      widget.recordLabel,
                      primary: true,
                      busy: widget.busy,
                      onTap: () {
                        if (validation != null) {
                          setState(() => _triedRecord = true);
                          return;
                        }
                        if (_triedRecord) setState(() => _triedRecord = false);
                        widget.onRecord(input);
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

  Widget _choice(_HexEvidence choice, String label) => KitTextControl(
    label,
    selected: _hexChoice == choice,
    onTap: () {
      if (_hexChoice != choice) {
        setState(() {
          _hexChoice = choice;
          _shareTxid = false;
        });
        _changed();
      }
    },
  );
}
