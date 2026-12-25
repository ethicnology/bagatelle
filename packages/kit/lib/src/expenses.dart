import 'package:flutter/widgets.dart';
import 'package:primitives/primitives.dart';

import 'amount.dart';
import 'controls.dart';
import 'theme.dart';

/// Consumption summary, separate from what the viewer owes or is owed.
class KitStaySummaryStrip extends StatelessWidget {
  const KitStaySummaryStrip({
    super.key,
    required this.share,
    this.onOpenBreakdown,
    this.timeTravel,
  });

  final KitAmount share;
  final VoidCallback? onOpenBreakdown;
  final KitTimeTravelCard? timeTravel;

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final summary = Row(
      children: [
        Flexible(child: Text('Ta part du séjour · ', style: type.style(15))),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: KitFormattedAmount(amount: share),
          ),
        ),
        if (onOpenBreakdown != null) Text(' ›', style: type.body),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (onOpenBreakdown != null)
          KitControl(
            label: 'Ta part du séjour, ${share.spoken}',
            onTap: onOpenBreakdown,
            alignment: Alignment.centerLeft,
            child: summary,
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: summary,
          ),
        if (timeTravel case final card?) _TimeTravelDisclosure(card: card),
      ],
    );
  }
}

class _TimeTravelDisclosure extends StatefulWidget {
  const _TimeTravelDisclosure({required this.card});
  final KitTimeTravelCard card;

  @override
  State<_TimeTravelDisclosure> createState() => _TimeTravelDisclosureState();
}

class _TimeTravelDisclosureState extends State<_TimeTravelDisclosure> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      KitTextControl(
        'Et si gardé en bitcoin ${_expanded ? '▴' : '▾'}',
        onTap: () => setState(() => _expanded = !_expanded),
        toggled: _expanded,
      ),
      if (_expanded) widget.card,
    ],
  );
}

class KitTimeTravelCard extends StatelessWidget {
  const KitTimeTravelCard({
    super.key,
    required this.frozen,
    required this.current,
    required this.delta,
    this.frozenRate,
  });

  final KitAmount frozen;
  final KitAmount current;

  /// Feature-supplied hypothetical direction and change, not a posted debt.
  final String delta;
  final String? frozenRate;

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    return Container(
      decoration: BoxDecoration(
        color: type.colors.field,
        border: Border.all(color: type.colors.hairline),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Hypothèse · n’affecte pas les soldes', style: type.caption),
          const SizedBox(height: 12),
          _amount(type, 'Au moment de la dépense · T0', frozen),
          if (frozenRate case final rate?) Text(rate, style: type.caption),
          const SizedBox(height: 12),
          _amount(type, 'Aujourd’hui · T_now', current),
          const SizedBox(height: 8),
          Text(delta, style: type.body),
        ],
      ),
    );
  }

  Widget _amount(KitTypography type, String label, KitAmount amount) => Wrap(
    spacing: 12,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(label, style: type.body),
      KitFormattedAmount(amount: amount, style: type.amountMedium),
    ],
  );
}

class KitExpenseListTile extends StatelessWidget {
  const KitExpenseListTile({
    super.key,
    required this.title,
    required this.payer,
    required this.amount,
    this.category,
    this.frozenSats,
    this.frozenRateLabel,
    this.redacted = false,
    this.kind = ExpenseKind.expense,
    this.verification = VerificationStatus.none,
    this.onTap,
  });

  final String title;
  final String payer;
  final String? category;
  final KitAmount amount;
  final KitAmount? frozenSats;
  final String? frozenRateLabel;
  final bool redacted;
  final ExpenseKind kind;
  final VerificationStatus verification;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final displayTitle = redacted ? '[Libellé purgé]' : title;
    final tag = switch (kind) {
      ExpenseKind.expense => '',
      ExpenseKind.advance => ' · Avance',
      ExpenseKind.refund => ' · Remboursement',
    };
    final status = switch (verification) {
      VerificationStatus.none => null,
      VerificationStatus.unverifiedRef => 'Réf.',
      VerificationStatus.preimageVerified => '✓ Preimage',
      VerificationStatus.payeeConfirmed => '✓ Confirmé',
      VerificationStatus.contested => 'Contesté',
    };
    final subtitle =
        '${kind == ExpenseKind.refund ? 'Reçu' : 'Payé'} par $payer$tag';
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            if (category case final category?) ...[
              Text(category, style: type.caption),
              const SizedBox(width: 10),
            ],
            Expanded(
              flex: 3,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    displayTitle,
                    style: type.style(16, weight: 600),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    subtitle,
                    style: type.caption,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (status != null) Text(status, style: type.caption),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              flex: 2,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: KitFormattedAmount(amount: amount),
                  ),
                  if (frozenSats case final frozen?)
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: KitFormattedAmount(
                        amount: frozen,
                        prefix: '≈ ',
                        semanticPrefix: 'Cours figé, environ',
                        style: type.caption,
                      ),
                    ),
                  if (frozenRateLabel case final label?)
                    Text(label, style: type.caption, textAlign: TextAlign.end),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return onTap == null
        ? content
        : KitControl(
            label: [
              ?category,
              displayTitle,
              subtitle,
              amount.spoken,
              if (frozenSats case final frozen?)
                'Cours figé : ${frozen.spoken}',
              ?frozenRateLabel,
              ?status,
            ].join('. '),
            onTap: onTap,
            child: content,
          );
  }
}

/// Quiet monochrome balance hero for the mobile expenses pane.
class KitPersonalBalance extends StatelessWidget {
  const KitPersonalBalance({
    super.key,
    required this.eyebrow,
    required this.balance,
    this.otherPocketLabel,
    this.otherPocket,
    this.onOpenOtherPocket,
    this.pendingLabel,
    this.onReview,
  });

  final String eyebrow;
  final KitAmount balance;
  final String? otherPocketLabel;
  final KitAmount? otherPocket;
  final VoidCallback? onOpenOtherPocket;
  final String? pendingLabel;
  final VoidCallback? onReview;

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(eyebrow, style: type.caption),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: KitFormattedAmount(
            amount: balance,
            style: type.amountBalanceHero,
          ),
        ),
        if (otherPocket case final amount?)
          KitControl(
            alignment: Alignment.centerLeft,
            label: '${otherPocketLabel ?? ''} ${amount.spoken}',
            onTap: onOpenOtherPocket,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: KitFormattedAmount(
                amount: amount,
                prefix: otherPocketLabel == null ? null : '$otherPocketLabel ',
                style: type.style(16, color: type.colors.secondary),
              ),
            ),
          ),
        if (pendingLabel case final label? when onReview != null)
          KitTextControl(
            label,
            onTap: onReview,
            alignment: Alignment.centerLeft,
          ),
      ],
    );
  }
}
