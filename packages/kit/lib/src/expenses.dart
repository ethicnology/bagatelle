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
    this.onOpenBreakdown,
    this.compactLabels,
  });

  final KitAmount share;
  final KitAmount? groupTotal;
  final VoidCallback? onOpenBreakdown;
  final (String group, String share)? compactLabels;

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final strings = KitTheme.stringsOf(context);
    final total = groupTotal;
    String compactAmount(KitAmount amount) => amount.plainTextFor(
      KitTheme.bitcoinUnitOf(context),
      groupSeparator: strings.groupSeparator,
      decimalSeparator: strings.decimalSeparator,
    );
    final Widget summary = switch ((compactLabels, groupTotal)) {
      ((final groupLabel, final shareLabel)?, final total?) => Text(
        '$groupLabel ${compactAmount(total)}\u00a0· $shareLabel ${compactAmount(share)}',
        style: type.caption,
      ),
      _ =>
        total != null
            ? Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(strings.groupTotal, style: type.caption),
                        KitFormattedAmount(amount: total),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(strings.myShare, style: type.caption),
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
                    child: Text(
                      strings.yourStaySharePrefix,
                      style: type.style(15),
                    ),
                  ),
                  Flexible(child: KitFormattedAmount(amount: share)),
                  if (onOpenBreakdown != null) Text(' ›', style: type.body),
                ],
              ),
    };
    return onOpenBreakdown != null
        ? KitControl(
            label: total != null
                ? strings.groupTotalAndShareLabel(
                    total.spokenIn(context),
                    share.spokenIn(context),
                  )
                : strings.yourStayShareLabel(share.spokenIn(context)),
            onTap: onOpenBreakdown,
            alignment: Alignment.centerLeft,
            child: summary,
          )
        : Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: summary,
          );
  }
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
    final strings = KitTheme.stringsOf(context);
    return Container(
      decoration: BoxDecoration(
        color: type.colors.field,
        border: Border.all(color: type.colors.hairline),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(strings.timeTravelDisclaimer, style: type.caption),
          const SizedBox(height: 12),
          _amount(type, strings.atTimeOfExpense, frozen),
          if (frozenRate case final rate?) Text(rate, style: type.caption),
          const SizedBox(height: 12),
          _amount(type, strings.valueToday, current),
          const SizedBox(height: 8),
          KitFormattedAmount(
            amount: delta,
            suffix: strings.deltaSuffix,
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
    this.payerMark,
    this.payerLabel,
    this.statusLabel,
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
  final Widget? payerMark;
  final String? payerLabel;
  final String? statusLabel;

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final strings = KitTheme.stringsOf(context);
    final resolvedCategory = categoryKind ?? KitCategoryKind.tryParse(category);
    final displayTitle = redacted ? strings.redactedTitle : title;
    final tag = switch (kind) {
      ExpenseKind.expense => '',
      ExpenseKind.advance => strings.advanceTag,
      ExpenseKind.refund => strings.refundTag,
    };
    final status = switch (verification) {
      VerificationStatus.none => null,
      VerificationStatus.unverifiedRef => strings.verificationUnverifiedRef,
      VerificationStatus.preimageVerified =>
        strings.verificationPreimageVerified,
      VerificationStatus.payeeConfirmed => strings.verificationPayeeConfirmed,
      VerificationStatus.contested => strings.verificationContested,
    };
    final paid =
        payerLabel ??
        (kind == ExpenseKind.refund
            ? strings.receivedBy(payer)
            : strings.paidBy(payer));
    final subtitle = ['$paid$tag', ?statusLabel].join(' · ');
    final label = [
      if (resolvedCategory != null)
        strings.categoryLabel(resolvedCategory)
      else
        ?category,
      displayTitle,
      subtitle,
      amount.spokenIn(context),
      if (frozenSats case final frozen?)
        strings.frozenRateSemantic(frozen.spokenIn(context)),
      ?frozenRateLabel,
      ?status,
    ].join('. ');
    return KitAmountRow(
      title: displayTitle,
      subtitle: subtitle,
      label: label,
      amount: amount,
      leading: payerMark,
      subtitleIcon: resolvedCategory == null
          ? null
          : KitCategoryIcon(
              category: resolvedCategory,
              size: 14,
              color: type.colors.ink,
            ),
      minHeight: 60,
      onTap: onTap,
    );
  }
}

/// One complete spoken amount and a wrapping title, shared by lists and detail.
class KitAmountRow extends StatelessWidget {
  const KitAmountRow({
    super.key,
    required this.title,
    required this.amount,
    this.label,
    this.subtitle,
    this.leading,
    this.subtitleIcon,
    this.minHeight = 48,
    this.onTap,
    this.chevron = false,
  });

  final String title;
  final KitAmount amount;
  final String? label;
  final String? subtitle;
  final Widget? leading;
  final Widget? subtitleIcon;
  final double minHeight;
  final VoidCallback? onTap;
  final bool chevron;

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final amountStyle = type.style(16, weight: 800);
    final large = MediaQuery.textScalerOf(context).scale(15) > 19.5;
    final value = KitFormattedAmount(
      amount: amount,
      style: amountStyle,
      keepWhole: true,
    );
    final content = ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: LayoutBuilder(
          builder: (context, box) {
            final text = TextPainter(
              text: TextSpan(
                text: amount.plainTextFor(KitTheme.bitcoinUnitOf(context)),
                style: amountStyle,
              ),
              textDirection: Directionality.of(context),
              textScaler: MediaQuery.textScalerOf(context),
            )..layout();
            final amountWidth = text.width;
            final stack = large || amountWidth > box.maxWidth * .44;
            text.dispose();
            final description = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: type.style(16, weight: 700)),
                if (subtitle case final subtitle?)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!stack && subtitleIcon != null) ...[
                        subtitleIcon!,
                        const SizedBox(width: 4),
                      ],
                      Flexible(child: Text(subtitle, style: type.caption)),
                    ],
                  ),
                if (stack) value,
              ],
            );
            return Row(
              children: [
                if (leading != null) ...[leading!, const SizedBox(width: 8)],
                Expanded(child: description),
                if (!stack) ...[
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: box.maxWidth * .44),
                    child: value,
                  ),
                ],
                if (chevron) ...[const SizedBox(width: 8), const KitNextIcon()],
              ],
            );
          },
        ),
      ),
    );
    final spokenLabel =
        label ?? [title, ?subtitle, amount.spokenIn(context)].join('. ');
    return onTap == null
        ? Semantics(label: spokenLabel, excludeSemantics: true, child: content)
        : KitControl(label: spokenLabel, onTap: onTap, child: content);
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
    final strings = KitTheme.stringsOf(context);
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
                  label: strings.searchExpensePlaceholder,
                  onChanged: widget.onSearchChanged,
                ),
              )
            else
              KitTextControl(
                strings.search,
                size: 13,
                onTap: () => setState(() => _searchOpen = true),
              ),
            if (showInput)
              KitTextControl(
                '×',
                label: strings.clearSearch,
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
                  strings.allParticipants,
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
    this.pendingLabel,
    this.onReview,
    this.status,
  });

  final String? eyebrow;
  final KitAmount? balance;
  final String? status;
  final VoidCallback? onTapBalance;
  final String? pendingLabel;
  final VoidCallback? onReview;

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final amount = balance;
    final strings = KitTheme.stringsOf(context);
    final interactive = amount != null && onTapBalance != null;
    final large = MediaQuery.textScalerOf(context).scale(15) > 22;
    final heroAmount = amount == null
        ? null
        : KitFormattedAmount(
            amount: amount,
            keepWhole: true,
            style: type.style(
              large ? 30 : 44,
              lineHeight: large ? 34 : 46,
              weight: 800,
              letterSpacing: -1.4,
            ),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (status case final status?)
          Text(status, style: type.style(large ? 15 : 21, weight: 800)),
        if (eyebrow case final eyebrow?)
          ExcludeSemantics(
            excluding: interactive,
            child: Text(
              eyebrow,
              style: type.style(12, weight: 700, color: type.colors.secondary),
            ),
          ),
        if (heroAmount != null)
          if (onTapBalance case final tap?)
            KitControl(
              alignment: Alignment.centerLeft,
              label: [
                ?eyebrow,
                amount!.spokenIn(context),
                if (amount.pocket.isSats)
                  KitTheme.bitcoinUnitOf(context) == BitcoinUnit.sats
                      ? strings.switchToBtc
                      : strings.switchToSats,
              ].join('. '),
              onTap: tap,
              child: heroAmount,
            )
          else
            heroAmount,
        if (pendingLabel case final label? when onReview != null)
          KitTextControl(
            label,
            onTap: onReview,
            alignment: Alignment.centerLeft,
            padding: EdgeInsets.zero,
            trailing: const KitNextIcon(),
          ),
      ],
    );
  }
}

class KitOtherPocketRow extends StatelessWidget {
  const KitOtherPocketRow({
    super.key,
    required this.summary,
    required this.onTap,
    this.amount,
  });

  final String summary;
  final KitAmount? amount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final strings = KitTheme.stringsOf(context);
    final unit = KitTheme.bitcoinUnitOf(context);
    final value = amount;
    final satoshi = value?.pocket.isSats == true && unit == BitcoinUnit.sats;
    final style = type.style(12, weight: 700, color: type.colors.secondary);
    final display = value == null
        ? summary
        : '$summary ${value.sign}${value.digitsFor(unit, strings.groupSeparator, strings.decimalSeparator)}\u00a0${value.displayUnitFor(unit)}';
    return KitControl(
      label: value == null ? summary : '$summary ${value.spokenIn(context)}',
      onTap: onTap,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: satoshi
                ? Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: '$display\u00a0'),
                        WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: KitSatoshiGlyph(
                            fontSize: MediaQuery.textScalerOf(context).scale(12),
                            color: type.colors.secondary,
                          ),
                        ),
                      ],
                    ),
                    style: style,
                  )
                : Text(display, style: style),
          ),
          const SizedBox(width: 6),
          const KitNextIcon(),
        ],
      ),
    );
  }
}
