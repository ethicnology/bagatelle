import 'package:flutter/semantics.dart' show SemanticsRole;
import 'package:flutter/widgets.dart';
import 'package:primitives/primitives.dart';

import 'amount.dart';
import 'controls.dart';
import 'icons.dart';
import 'strings.dart';
import 'theme.dart';

String _recordLabel(
  bool? viewerIsPayer, [
  KitStrings strings = const KitStrings.fr(),
]) => switch (viewerIsPayer) {
  true => strings.iPaid,
  false => strings.iReceived,
  null => strings.iSettled,
};

/// Feature code provides the notification and recording actions separately.
class KitSettlementActionCard extends StatelessWidget {
  const KitSettlementActionCard({
    super.key,
    required this.from,
    required this.to,
    required this.amount,
    this.onQuickMarkPaid,
    this.quickMarkPaidLabel,
    this.onRequest,
    this.onRecord,
    this.onReminder,
    this.requestRemaining,
    this.requestBlocked,
    this.viewerIsPayer,
    this.transferLabel,
    String? recordLabel,
  }) : _customRecordLabel = recordLabel;

  final String from;
  final String to;
  final KitAmount amount;
  final VoidCallback? onQuickMarkPaid;
  final String? quickMarkPaidLabel;
  final VoidCallback? onRequest;
  final VoidCallback? onRecord;
  final VoidCallback? onReminder;
  final KitAmount? requestRemaining;
  final String? requestBlocked;
  final bool? viewerIsPayer;
  final String? transferLabel;
  final String? _customRecordLabel;
  String get recordLabel => _customRecordLabel ?? _recordLabel(viewerIsPayer);

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final strings = KitTheme.stringsOf(context);
    final effectiveRecordLabel =
        _customRecordLabel ?? _recordLabel(viewerIsPayer, strings);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: type.colors.hairline)),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              label: transferLabel,
              excludeSemantics: transferLabel != null,
              child: Wrap(
                spacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('$from → $to ·', style: type.body),
                  KitFormattedAmount(amount: amount),
                ],
              ),
            ),
            if (requestRemaining case final remaining?)
              Semantics(
                liveRegion: true,
                child: KitFormattedAmount(
                  amount: remaining,
                  prefix: strings.openRequestPrefix,
                  style: type.caption,
                ),
              ),
            Wrap(
              spacing: 4,
              children: [
                if (onRecord case final record?)
                  KitTextControl(
                    onQuickMarkPaid != null
                        ? strings.detailsOrBitcoin
                        : effectiveRecordLabel,
                    primary: true,
                    onTap: record,
                  ),
                if (onQuickMarkPaid case final quick?)
                  KitTextControl(
                    quickMarkPaidLabel ?? strings.markAsPaid,
                    primary: onRecord == null,
                    onTap: quick,
                  ),
                if (onRequest case final request?)
                  KitTextControl(strings.request, onTap: request),
                if (onReminder case final reminder?)
                  KitTextControl(strings.copyOrShareReminder, onTap: reminder),
              ],
            ),
            if (requestBlocked case final reason?) ...[
              const SizedBox(height: 8),
              Text(reason, style: type.caption),
              KitTextControl(strings.request, onTap: null),
            ],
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
              title: KitTheme.stringsOf(context).whyThisAmount,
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

typedef KitRepaymentPresentation = ({
  String title,
  String headline,
  String? debt,
  String amountLabel,
  String help,
  String? adjustment,
  String? numericConsent,
  bool consentGiven,
  VoidCallback? confirmConsent,
  String evidence,
  Widget? secondaryAction,
});

class KitPendingRepaymentBanner extends StatelessWidget {
  const KitPendingRepaymentBanner({
    super.key,
    required this.summary,
    required this.status,
    required this.announce,
    this.group,
    this.spokenStatus,
    this.action,
    this.undo,
    this.maximum,
    this.remaining,
    this.window,
  });

  final String summary, status;
  final bool announce;
  final String? group, maximum, spokenStatus;
  final Widget? action, undo;
  final Duration? remaining, window;

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final time = remaining;
    final total = window;
    final animate =
        time != null &&
        total != null &&
        time > Duration.zero &&
        !KitMotion.reduced(context);
    return ColoredBox(
      color: type.colors.field,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final stacked =
                    action != null ||
                    MediaQuery.textScalerOf(context).scale(15) >= 22;
                final body = Semantics(
                  liveRegion: announce,
                  label: [
                    summary,
                    spokenStatus ?? status,
                    ?group,
                    if (maximum case final limit?
                        when KitMotion.reduced(context))
                      limit,
                  ].join(' · '),
                  excludeSemantics: true,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('$summary · $status', style: type.caption),
                      if (group case final name?)
                        Text(name, style: type.caption),
                      if (maximum case final limit?
                          when KitMotion.reduced(context))
                        Text(limit, style: type.caption),
                    ],
                  ),
                );
                if (!stacked && undo != null) {
                  return Row(
                    children: [
                      Expanded(child: body),
                      const SizedBox(width: 8),
                      SizedBox(width: constraints.maxWidth * 0.40, child: undo),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    body,
                    if (action != null || undo != null)
                      Wrap(children: [?action, ?undo]),
                  ],
                );
              },
            ),
            if (animate)
              ExcludeSemantics(
                child: TweenAnimationBuilder<double>(
                  duration: time,
                  tween: Tween(
                    begin: (time.inMicroseconds / total.inMicroseconds).clamp(
                      0.0,
                      1.0,
                    ),
                    end: 0,
                  ),
                  builder: (context, value, _) => Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FractionallySizedBox(
                      widthFactor: value,
                      child: ColoredBox(
                        key: const ValueKey('kit-repayment-progress'),
                        color: type.colors.secondary,
                        child: const SizedBox(height: 2),
                      ),
                    ),
                  ),
                ),
              )
            else
              ColoredBox(
                color: type.colors.hairline,
                child: const SizedBox(height: 1),
              ),
          ],
        ),
      ),
    );
  }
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
    this.quoteLocked = false,
    this.quoteLoading = true,
    this.amountController,
    this.onAmountChanged,
    this.recordStatus,
    this.onEvidenceChanged,
    this.canRecord = true,
    this.recordError,
    this.busy = false,
    this.viewerIsPayer,
    this.expectedPaymentHashHex,
    this.remainingDue,
    this.overpayment,
    this.overpaymentConfirmed = false,
    this.onOverpaymentConfirmedChanged,
    this.presentation,
    this.previousEvidence,
    this.replacementEvidenceLabel,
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
  final bool quoteLocked;
  final bool quoteLoading;
  final TextEditingController? amountController;
  final ValueChanged<String>? onAmountChanged;
  final String? recordStatus;
  final ValueChanged<KitEvidenceInput?>? onEvidenceChanged;
  final bool canRecord;
  final String? recordError;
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
  final KitRepaymentPresentation? presentation;
  final Widget? previousEvidence;
  final String? replacementEvidenceLabel;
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
  final _scroll = ScrollController();
  late bool _showBitcoinOptions =
      widget.amount.pocket.isSats ||
      widget.useBitcoin ||
      widget.previousEvidence != null;
  bool _showEvidence = false;
  bool _shareTxid = false;
  bool _triedRecord = false;
  _HexEvidence? _hexChoice;

  @override
  void didUpdateWidget(KitSettlementRecordSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.replacementEvidenceLabel != null &&
        widget.replacementEvidenceLabel == null) {
      _evidence.clear();
      _hexChoice = null;
      _shareTxid = false;
    }
  }

  @override
  void dispose() {
    _evidence.dispose();
    _scroll.dispose();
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
    final strings = KitTheme.stringsOf(context);
    final effectiveRecordLabel =
        widget._customRecordLabel ??
        _recordLabel(widget.viewerIsPayer, strings);
    final inset = MediaQuery.maybeOf(context)?.viewInsets.bottom ?? 0;
    final matchingHash = _matchingHash(_text);
    final previous = widget.previousEvidence;
    final replacement = widget.replacementEvidenceLabel;
    final input = previous == null || replacement != null
        ? _input(matchingHash)
        : null;
    final presentation = widget.presentation;
    final unit = KitTheme.bitcoinUnitOf(context);
    final size = MediaQuery.textScalerOf(context);
    final method = switch (widget.onUseBitcoin) {
      final choose? => Wrap(
        spacing: 12,
        alignment: previous == null
            ? WrapAlignment.center
            : WrapAlignment.start,
        children: [
          KitTextControl(
            strings.inCurrency(widget.amount.pocket.code),
            onTap: widget.busy ? null : () => choose(false),
            selected: !widget.useBitcoin,
          ),
          KitTextControl(
            widget.quoteLocked
                ? 'sats · ${strings.lockedQuoteLabel}'
                : strings.inSatsAtCurrentRate,
            onTap: widget.busy ? null : () => choose(true),
            selected: widget.useBitcoin,
          ),
        ],
      ),
      null => null,
    };
    final validation = !widget.amount.hasPositiveAmount
        ? strings.enterPositiveAmount
        : widget.overpayment != null && !widget.overpaymentConfirmed
        ? (presentation == null
              ? strings.confirmOverpaymentBeforeRecording
              : widget.recordError)
        : _text.isNotEmpty && input == null
        ? strings.chooseValidEvidenceType
        : !widget.canRecord
        ? (widget.recordError ?? strings.defaultRecordError)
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
                title: presentation?.title ?? effectiveRecordLabel,
                onDismiss: widget.onDismiss,
                onBack: widget.onBack,
              ),
              if (presentation != null)
                ColoredBox(
                  color: type.colors.hairline,
                  child: const SizedBox(height: 1),
                ),
              Expanded(
                child: RawScrollbar(
                  controller: _scroll,
                  thumbVisibility: presentation != null && size.scale(15) >= 22,
                  thumbColor: type.colors.secondary,
                  child: ListView(
                    controller: _scroll,
                    padding: EdgeInsets.all(presentation == null ? 20 : 16),
                    children: [
                      if (presentation case final layout?) ...[
                        Text(
                          layout.headline,
                          style: type.style(21, weight: 800),
                        ),
                        if (layout.debt case final debt?) ...[
                          const SizedBox(height: 8),
                          Text(debt, style: type.caption),
                        ],
                        const SizedBox(height: 14),
                        Text(
                          layout.amountLabel,
                          style: type.style(
                            13,
                            weight: 700,
                            color: type.colors.secondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        if (widget.amountController case final controller?)
                          DecoratedBox(
                            decoration: BoxDecoration(
                              border: Border.all(color: type.colors.hairline),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: KitTextInput(
                                    key: const ValueKey('kit-repayment-amount'),
                                    controller: controller,
                                    label: layout.amountLabel,
                                    height: size.scale(22) > 33 ? 68 : 56,
                                    textStyle: type.style(23, weight: 800),
                                    keyboardType:
                                        TextInputType.numberWithOptions(
                                          decimal:
                                              widget.amount.pocket.decimals >
                                                  0 ||
                                              (widget.amount.pocket.isSats &&
                                                  unit == BitcoinUnit.btc),
                                        ),
                                    onChanged: widget.onAmountChanged,
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  child: Text(
                                    widget.amount.displayUnitFor(unit),
                                    style: type.style(14, weight: 800),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 12),
                        Text(layout.help, style: type.caption),
                        if (layout.adjustment case final adjustment?) ...[
                          const SizedBox(height: 12),
                          Text(adjustment, style: type.style(15, weight: 700)),
                        ],
                        if (layout.numericConsent case final consent?) ...[
                          const SizedBox(height: 12),
                          KitTextControl(
                            consent,
                            secondary: true,
                            toggled: layout.consentGiven,
                            onTap: widget.busy ? null : layout.confirmConsent,
                          ),
                        ],
                      ] else ...[
                        Text(
                          widget.transfer,
                          style: type.style(18, weight: 700),
                          textAlign: TextAlign.center,
                        ),
                        Center(
                          child:
                              widget.amount.pocket.isSats &&
                                  widget.onToggleBitcoinUnit != null
                              ? KitControl(
                                  label:
                                      KitTheme.bitcoinUnitOf(context) ==
                                          BitcoinUnit.sats
                                      ? strings.switchToBtc
                                      : strings.switchToSats,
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
                              KitTheme.bitcoinUnitOf(context) ==
                                      BitcoinUnit.sats
                                  ? strings.showInBtc
                                  : strings.showInSats,
                              size: 13,
                              onTap: widget.onToggleBitcoinUnit,
                            ),
                          ),
                        if (widget.amountController case final controller?)
                          KitTextInput(
                            controller: controller,
                            label: strings.amountAlreadySettled,
                            keyboardType: TextInputType.numberWithOptions(
                              decimal:
                                  widget.amount.pocket.decimals > 0 ||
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
                              prefix: strings.remainingDuePrefix,
                              style: type.caption,
                            ),
                          ),
                        if (widget.overpayment case final overpayment?) ...[
                          const SizedBox(height: 8),
                          Semantics(
                            liveRegion: true,
                            child: KitFormattedAmount(
                              amount: overpayment,
                              prefix: strings.overpaymentPrefix,
                              suffix: strings.overpaymentSuffix,
                              style: type.style(
                                14,
                                weight: 600,
                                color: KitColors.coral,
                              ),
                            ),
                          ),
                          KitControl(
                            label: strings.confirmOverpayment,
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
                                    strings.confirmOverpayment,
                                    style: type.body,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                      if (widget.onToggleBitcoinUnit case final toggle?
                          when presentation != null)
                        KitTextControl(
                          unit == BitcoinUnit.sats
                              ? strings.showInBtc
                              : strings.showInSats,
                          onTap: toggle,
                        ),
                      if (widget.recordStatus case final status?)
                        Semantics(
                          liveRegion: true,
                          child: Text(status, style: type.body),
                        ),
                      if (presentation != null) const SizedBox(height: 12),
                      if (previous != null && method != null) method,
                      KitTextControl(
                        presentation?.evidence ??
                            strings.bitcoinAndEvidenceOptions,
                        trailing: KitChevronIcon(up: _showBitcoinOptions),
                        toggled: _showBitcoinOptions,
                        size: 14,
                        alignment: presentation == null
                            ? Alignment.center
                            : Alignment.centerLeft,
                        trailingAtEnd: presentation != null,
                        padding: presentation == null
                            ? null
                            : const EdgeInsets.symmetric(vertical: 12),
                        onTap: () => setState(
                          () => _showBitcoinOptions = !_showBitcoinOptions,
                        ),
                      ),
                      if (_showBitcoinOptions) ...[
                        if (previous == null && method != null) method,
                        if (widget.useBitcoin &&
                            (widget.nowQuote != null || widget.quoteLoading))
                          Center(
                            child: switch (widget.nowQuote) {
                              final quote? => KitFormattedAmount(
                                amount: quote,
                                suffix:
                                    ' · ${widget.quoteLocked ? strings.lockedQuoteLabel : strings.currentQuoteLabel}',
                                style: type.caption,
                              ),
                              null => Text(
                                strings.fetchingCurrentRate,
                                style: type.caption,
                                textAlign: TextAlign.center,
                              ),
                            },
                          ),
                        ?previous,
                        if (previous == null)
                          KitTextControl(
                            !_showEvidence && _text.isNotEmpty && input == null
                                ? strings.evidenceToSpecify
                                : strings.attachEvidence,
                            trailing: KitChevronIcon(up: _showEvidence),
                            toggled: _showEvidence,
                            onTap: () =>
                                setState(() => _showEvidence = !_showEvidence),
                          ),
                        if ((previous == null && _showEvidence) ||
                            replacement != null) ...[
                          KitTextInput(
                            controller: _evidence,
                            label: replacement ?? strings.evidenceOptional,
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
                                      strings.preimageVerified,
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
                                _choice(
                                  _HexEvidence.preimage,
                                  strings.preimage,
                                ),
                                _choice(
                                  _HexEvidence.paymentHash,
                                  strings.paymentHash,
                                ),
                                _choice(_HexEvidence.txid, strings.txid),
                              ],
                            ),
                            if (_hexChoice == _HexEvidence.preimage)
                              Text(
                                strings.enterInvoiceOrHashThenPreimage,
                                style: type.caption,
                              ),
                          ],
                          if (input?.kind == KitEvidenceKind.onChainReference)
                            KitControl(
                              label: strings.shareTxidWithGroup,
                              role: SemanticsRole.none,
                              toggled: _shareTxid,
                              onTap: () {
                                setState(() => _shareTxid = !_shareTxid);
                                _changed();
                              },
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  KitCheckIcon(
                                    boxed: true,
                                    checked: _shareTxid,
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      strings.shareTxidWithGroup,
                                      style: type.body,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ],
                      if (presentation?.secondaryAction case final action?) ...[
                        const SizedBox(height: 12),
                        ColoredBox(
                          color: type.colors.hairline,
                          child: const SizedBox(height: 1),
                        ),
                        const SizedBox(height: 12),
                        action,
                      ],
                    ],
                  ),
                ),
              ),
              if (presentation != null)
                ColoredBox(
                  color: type.colors.hairline,
                  child: const SizedBox(height: 1),
                ),
              Padding(
                padding: presentation == null
                    ? const EdgeInsets.fromLTRB(20, 0, 20, 12)
                    : const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if ((presentation != null || _triedRecord) &&
                        validation != null &&
                        !widget.busy) ...[
                      Text(validation, style: type.caption),
                      if (presentation != null) const SizedBox(height: 8),
                    ],
                    KitTextControl(
                      effectiveRecordLabel,
                      primary: true,
                      busy: widget.busy,
                      onTap: presentation != null && validation != null
                          ? null
                          : () {
                              if (validation != null) {
                                setState(() => _triedRecord = true);
                                return;
                              }
                              if (_triedRecord) {
                                setState(() => _triedRecord = false);
                              }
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
