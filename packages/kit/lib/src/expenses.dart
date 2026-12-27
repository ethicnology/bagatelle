import 'package:flutter/widgets.dart';
import 'package:primitives/primitives.dart';

import 'amount.dart';
import 'controls.dart';
import 'icons.dart';
import 'theme.dart';

/// Consumption summary, separate from what the viewer owes or is owed.
class KitStaySummaryStrip extends StatelessWidget {
  const KitStaySummaryStrip({
    super.key,
    required this.share,
    this.groupTotal,
    this.groupTotalFormatted,
    this.onOpenBreakdown,
    this.timeTravel,
  });

  final KitAmount share;
  final KitAmount? groupTotal;
  final String? groupTotalFormatted;
  final VoidCallback? onOpenBreakdown;
  final KitTimeTravelCard? timeTravel;

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final hasGroupTotal = groupTotal != null || groupTotalFormatted != null;
    final Widget summary = hasGroupTotal
        ? Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Total du groupe', style: type.caption),
                    if (groupTotal case final total?)
                      KitFormattedAmount(amount: total)
                    else
                      Text(
                        groupTotalFormatted!,
                        style: type.style(16, weight: 700),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Ma part', style: type.caption),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(child: KitFormattedAmount(amount: share)),
                        if (onOpenBreakdown != null)
                          Text(' ›', style: type.body),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          )
        : Row(
            children: [
              Flexible(
                child: Text('Ta part du séjour · ', style: type.style(15)),
              ),
              Flexible(child: KitFormattedAmount(amount: share)),
              if (onOpenBreakdown != null) Text(' ›', style: type.body),
            ],
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (onOpenBreakdown != null)
          KitControl(
            label: hasGroupTotal
                ? 'Total du groupe ${groupTotal?.spoken ?? groupTotalFormatted}. Ma part, ${share.spoken}'
                : 'Ta part du séjour, ${share.spoken}',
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
        'Et si gardé en bitcoin',
        trailing: KitChevronIcon(up: _expanded),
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
  final KitAmount delta;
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
          _amount(type, 'Au moment de la dépense', frozen),
          if (frozenRate case final rate?) Text(rate, style: type.caption),
          const SizedBox(height: 12),
          _amount(type, 'Valeur aujourd’hui', current),
          const SizedBox(height: 8),
          KitFormattedAmount(
            amount: delta,
            suffix: ' d’écart',
            style: type.body,
          ),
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
    this.categoryKind,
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
  final KitCategoryKind? categoryKind;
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
    final resolvedCategory = categoryKind ?? KitCategoryKind.tryParse(category);
    final displayTitle = redacted ? '[Libellé purgé]' : title;
    final tag = switch (kind) {
      ExpenseKind.expense => '',
      ExpenseKind.advance => ' · Avance',
      ExpenseKind.refund => ' · Remboursement',
    };
    final status = switch (verification) {
      VerificationStatus.none => null,
      VerificationStatus.unverifiedRef => 'Réf.',
      VerificationStatus.preimageVerified => 'Preimage vérifiée',
      VerificationStatus.payeeConfirmed => 'Confirmé',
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
            if (resolvedCategory != null) ...[
              KitCategoryIcon(
                category: resolvedCategory,
                size: 18,
                color: type.colors.secondary,
              ),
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
                ],
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              flex: 2,
              child: Align(
                alignment: Alignment.centerRight,
                child: KitFormattedAmount(amount: amount),
              ),
            ),
          ],
        ),
      ),
    );
    final label = [
      if (resolvedCategory != null) resolvedCategory.label else ?category,
      displayTitle,
      subtitle,
      amount.spoken,
      if (frozenSats case final frozen?) 'Cours figé : ${frozen.spoken}',
      ?frozenRateLabel,
      ?status,
    ].join('. ');
    return onTap == null
        ? Semantics(label: label, excludeSemantics: true, child: content)
        : KitControl(label: label, onTap: onTap, child: content);
  }
}

/// Collapsible search input and participant/category filter chips for expenses.
class KitExpenseFilterBar extends StatefulWidget {
  const KitExpenseFilterBar({
    super.key,
    required this.searchController,
    this.onSearchChanged,
    this.participants = const [],
    this.selectedParticipant,
    this.onParticipantSelected,
    this.selectedCategory,
    this.onCategorySelected,
    this.onClearCategory,
  });

  final TextEditingController searchController;
  final ValueChanged<String>? onSearchChanged;
  final List<({MemberId id, String name})> participants;
  final MemberId? selectedParticipant;
  final ValueChanged<MemberId?>? onParticipantSelected;
  final KitCategoryKind? selectedCategory;
  final ValueChanged<KitCategoryKind>? onCategorySelected;
  final VoidCallback? onClearCategory;

  @override
  State<KitExpenseFilterBar> createState() => _KitExpenseFilterBarState();
}

class _KitExpenseFilterBarState extends State<KitExpenseFilterBar> {
  bool _searchOpen = false;

  @override
  Widget build(BuildContext context) {
    final hasQuery = widget.searchController.text.isNotEmpty;
    final showInput = _searchOpen || hasQuery;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            if (showInput)
              Expanded(
                child: KitTextInput(
                  controller: widget.searchController,
                  label: 'Rechercher une dépense…',
                  onChanged: widget.onSearchChanged,
                ),
              )
            else
              KitTextControl(
                'Rechercher',
                size: 13,
                onTap: () => setState(() => _searchOpen = true),
              ),
            if (showInput)
              KitTextControl(
                '×',
                label: 'Effacer la recherche',
                size: 20,
                onTap: () {
                  widget.searchController.clear();
                  widget.onSearchChanged?.call('');
                  setState(() => _searchOpen = false);
                },
              ),
          ],
        ),
        if (widget.participants.isNotEmpty &&
            widget.onParticipantSelected != null)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                KitTextControl(
                  'Tous',
                  size: 13,
                  selected: widget.selectedParticipant == null,
                  onTap: () => widget.onParticipantSelected!(null),
                ),
                for (final p in widget.participants)
                  KitTextControl(
                    p.name,
                    size: 13,
                    selected: widget.selectedParticipant == p.id,
                    onTap: () => widget.onParticipantSelected!(
                      widget.selectedParticipant == p.id ? null : p.id,
                    ),
                  ),
              ],
            ),
          ),
        if (widget.onCategorySelected case final onCat?)
          KitCategoryStrip(
            selected: widget.selectedCategory,
            onSelected: onCat,
            showAll: true,
            onClear: widget.onClearCategory,
          ),
      ],
    );
  }
}

/// Quiet monochrome balance hero for the mobile expenses pane.
class KitPersonalBalance extends StatelessWidget {
  const KitPersonalBalance({
    super.key,
    required this.eyebrow,
    required this.balance,
    this.onTapBalance,
    this.otherPocketLabel,
    this.otherPocket,
    this.onOpenOtherPocket,
    this.pendingLabel,
    this.onReview,
  });

  final String eyebrow;
  final KitAmount balance;
  final VoidCallback? onTapBalance;
  final String? otherPocketLabel;
  final KitAmount? otherPocket;
  final VoidCallback? onOpenOtherPocket;
  final String? pendingLabel;
  final VoidCallback? onReview;

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final bitcoinUnit = KitTheme.bitcoinUnitOf(context);
    final heroAmount = KitFormattedAmount(
      amount: balance,
      style: type.amountBalanceHero,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(eyebrow, style: type.caption),
        if (onTapBalance case final tap?)
          KitControl(
            alignment: Alignment.centerLeft,
            label: balance.spokenFor(bitcoinUnit),
            onTap: tap,
            child: heroAmount,
          )
        else
          heroAmount,
        if (otherPocket case final amount?)
          KitControl(
            alignment: Alignment.centerLeft,
            label: '${otherPocketLabel ?? ''} ${amount.spokenFor(bitcoinUnit)}',
            onTap: onOpenOtherPocket,
            child: KitFormattedAmount(
              amount: amount,
              prefix: otherPocketLabel == null ? null : '$otherPocketLabel ',
              style: type.style(15, color: type.colors.secondary),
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
