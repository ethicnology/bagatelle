import 'package:flutter/semantics.dart' show SemanticsRole;
import 'package:flutter/widgets.dart';
import 'package:primitives/primitives.dart';

import 'amount.dart';
import 'controls.dart';
import 'icons.dart';
import 'theme.dart';

enum KitTab { expenses, balances }

/// The caller supplies content only, without its own shared header or bar.
class AdaptiveScaffold extends StatelessWidget {
  const AdaptiveScaffold({
    super.key,
    required this.groupName,
    required this.expenses,
    required this.balances,
    required this.activeTab,
    required this.onTabChanged,
    required this.onAddExpense,
    this.desktopExpenses,
    this.onOpenGroups,
    this.onOpenMenu,
    this.onExitPrototype,
    this.onSearch,
    this.searchLabel,
    this.mobileNotice,
  });

  final String groupName;
  final Widget expenses;
  final Widget balances;

  /// Optional version of [expenses] without the mobile balance hero.
  final Widget? desktopExpenses;
  final KitTab activeTab;
  final ValueChanged<KitTab> onTabChanged;
  final VoidCallback onAddExpense;
  final VoidCallback? onOpenGroups;
  final VoidCallback? onOpenMenu;
  final VoidCallback? onExitPrototype;
  final VoidCallback? onSearch;
  final String? searchLabel;
  final Widget? mobileNotice;

  @override
  Widget build(BuildContext context) {
    final theme = KitTheme.typeOf(context);
    final strings = KitTheme.stringsOf(context);
    return ColoredBox(
      color: theme.colors.field,
      child: DefaultTextStyle(
        style: theme.body,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 840;
            final medium = constraints.maxWidth >= 600;
            return Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: wide
                      ? 960
                      : medium
                      ? 540
                      : double.infinity,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 16, right: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: KitTextControl(
                                groupName,
                                label: strings.groupSwitcherLabel(groupName),
                                alignment: Alignment.centerLeft,
                                size:
                                    MediaQuery.textScalerOf(context).scale(15) >
                                        19.5
                                    ? 16
                                    : 22,
                                padding: EdgeInsets.zero,
                                fitSingleLine: true,
                                weight: 800,
                                onTap: onOpenGroups,
                                trailing: const KitChevronIcon(),
                              ),
                            ),
                            if (onExitPrototype case final exit?)
                              Flexible(
                                child: KitTextControl(
                                  strings.exitDemo,
                                  onTap: exit,
                                  fitSingleLine: true,
                                ),
                              ),
                            if ((activeTab == KitTab.expenses || wide) &&
                                (onSearch != null && searchLabel != null))
                              KitControl(
                                label: searchLabel!,
                                onTap: onSearch,
                                child: const KitSearchIcon(),
                              ),
                            KitControl(
                              label: strings.menu,
                              onTap: onOpenMenu,
                              child: const KitMoreIcon(),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: wide
                          ? Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                    child: _pane(
                                      theme,
                                      strings.balancesTab,
                                      balances,
                                    ),
                                  ),
                                  const SizedBox(width: 23),
                                  _VerticalRule(color: theme.colors.hairline),
                                  const SizedBox(width: 23),
                                  Expanded(
                                    child: _pane(
                                      theme,
                                      strings.expensesTab,
                                      desktopExpenses ?? expenses,
                                      trailing: KitTextControl(
                                        strings.newExpenseButton,
                                        primary: true,
                                        onTap: onAddExpense,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : IndexedStack(
                              index: activeTab.index,
                              sizing: StackFit.expand,
                              children: [
                                TickerMode(
                                  enabled: activeTab == KitTab.expenses,
                                  child: ExcludeFocus(
                                    excluding: activeTab != KitTab.expenses,
                                    child: expenses,
                                  ),
                                ),
                                TickerMode(
                                  enabled: activeTab == KitTab.balances,
                                  child: ExcludeFocus(
                                    excluding: activeTab != KitTab.balances,
                                    child: balances,
                                  ),
                                ),
                              ],
                            ),
                    ),
                    if (!wide) ...[
                      ?mobileNotice,
                      KitBottomCommandBar(
                        activeTab: activeTab,
                        onTabChanged: onTabChanged,
                        onAddExpense: onAddExpense,
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _pane(
    KitTypography theme,
    String title,
    Widget content, {
    Widget? trailing,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Semantics(
              header: true,
              child: Text(title, style: theme.style(18, weight: 700)),
            ),
          ),
          ?trailing,
        ],
      ),
      Expanded(child: content),
    ],
  );
}

/// A dismissible success line above the command bar, outside the scroll area.
class KitCommandNotice extends StatelessWidget {
  const KitCommandNotice(this.message, {super.key, required this.onDismiss});

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final strings = KitTheme.stringsOf(context);
    return ColoredBox(
      color: type.colors.field,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    message,
                    maxLines: 1,
                    style: type.style(16, weight: 800),
                  ),
                ),
              ),
            ),
            KitTextControl(
              '×',
              label: strings.close,
              size: 18,
              padding: EdgeInsets.zero,
              fitSingleLine: true,
              onTap: onDismiss,
            ),
          ],
        ),
      ),
    );
  }
}

class _VerticalRule extends StatelessWidget {
  const _VerticalRule({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) =>
      SizedBox(width: 1, child: ColoredBox(color: color));
}

class KitBottomCommandBar extends StatelessWidget {
  const KitBottomCommandBar({
    super.key,
    required this.activeTab,
    required this.onTabChanged,
    required this.onAddExpense,
  });

  final KitTab activeTab;
  final ValueChanged<KitTab> onTabChanged;
  final VoidCallback onAddExpense;

  @override
  Widget build(BuildContext context) {
    final colors = KitTheme.colorsOf(context);
    final strings = KitTheme.stringsOf(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.field,
        border: Border(top: BorderSide(color: colors.hairline)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 56,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    container: true,
                    explicitChildNodes: true,
                    role: SemanticsRole.tabBar,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        Expanded(
                          child: _tab(KitTab.expenses, strings.expensesTab),
                        ),
                        Expanded(
                          child: _tab(KitTab.balances, strings.balancesTab),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 48,
                  width: 56,
                  child: KitControl(
                    label: strings.addExpenseLabel,
                    primary: true,
                    onTap: onAddExpense,
                    child: CustomPaint(
                      size: const Size.square(16),
                      painter: _PlusPainter(colors.field),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _tab(KitTab tab, String label) => KitTextControl(
    label,
    onTap: () => onTabChanged(tab),
    size: 13,
    padding: EdgeInsets.zero,
    fitSingleLine: true,
    selected: activeTab == tab,
    role: SemanticsRole.tab,
  );
}

class _PlusPainter extends CustomPainter {
  const _PlusPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 4;
    canvas
      ..drawLine(
        Offset(size.width / 2, 1),
        Offset(size.width / 2, size.height - 1),
        paint,
      )
      ..drawLine(
        Offset(1, size.height / 2),
        Offset(size.width - 1, size.height / 2),
        paint,
      );
  }

  @override
  bool shouldRepaint(_PlusPainter oldDelegate) => oldDelegate.color != color;
}

class KitPocketSelector extends StatelessWidget {
  const KitPocketSelector({
    super.key,
    required this.pockets,
    required this.active,
    required this.onChanged,
    this.onToggleBitcoinUnit,
    this.segmentLabels,
  });

  final List<KitPocket> pockets;
  final KitPocket active;
  final ValueChanged<KitPocket> onChanged;
  final VoidCallback? onToggleBitcoinUnit;

  /// Optional localized visual and destination labels for equal-width segments.
  final ({String title, String destination}) Function(KitPocket)? segmentLabels;

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final bitcoinUnit = KitTheme.bitcoinUnitOf(context);
    if (segmentLabels case final labels? when pockets.length > 1) {
      return DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: type.colors.hairline)),
        ),
        child: Row(
          children: [
            for (final pocket in pockets)
              Expanded(
                child: KitControl(
                  selected: pocket.code == active.code,
                  label: labels(pocket).destination,
                  onTap: () => onChanged(pocket),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          width: 3,
                          color: pocket.code == active.code
                              ? type.colors.ink
                              : const Color(0x00000000),
                        ),
                      ),
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 4,
                          ),
                          child: Center(
                            child: Text(
                              labels(pocket).title,
                              textAlign: TextAlign.center,
                              style: type.style(
                                13,
                                weight: pocket.code == active.code ? 800 : 500,
                                color: pocket.code == active.code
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
              ),
          ],
        ),
      );
    }
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        if (pockets.length > 1)
          for (final pocket in pockets)
            KitControl(
              selected: pocket.code == active.code,
              label: pocket.isSats
                  ? (bitcoinUnit == BitcoinUnit.btc ? 'BTC' : 'sats')
                  : pocket.spokenUnit,
              onTap: () {
                if (pocket.isSats &&
                    pocket.code == active.code &&
                    onToggleBitcoinUnit != null) {
                  onToggleBitcoinUnit!();
                } else {
                  onChanged(pocket);
                }
              },
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      width: 2,
                      color: pocket.code == active.code
                          ? type.colors.ink
                          : type.colors.field,
                    ),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: KitPocketLabel(pocket, style: type.body),
                ),
              ),
            ),
      ],
    );
  }
}

/// A short, non-interactive fade at the scroll viewport's bottom edge.
class KitEdgeFade extends StatelessWidget {
  const KitEdgeFade({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      child,
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        height: 6,
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  KitTheme.colorsOf(context).field.withValues(alpha: 0),
                  KitTheme.colorsOf(context).field,
                ],
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

class KitDurabilityPill extends StatelessWidget {
  const KitDurabilityPill({super.key, required this.state});

  final DurabilityState state;

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final strings = KitTheme.stringsOf(context);
    final (label, hint) = switch (state) {
      DurabilityState.temporaryBrowserSession => (
        strings.durabilityTemporary,
        strings.durabilityTemporaryHint,
      ),
      DurabilityState.savedLocally => (strings.durabilitySavedLocally, null),
      DurabilityState.relayed => (strings.durabilityRelayed, null),
      DurabilityState.syncedWithPeers => (
        strings.durabilitySyncedWithPeers,
        null,
      ),
      DurabilityState.backupExported => (
        strings.durabilityBackupExported,
        null,
      ),
    };
    return Semantics(
      hint: hint,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: type.colors.hairline),
          borderRadius: const BorderRadius.all(Radius.circular(14)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
          child: Text(label, style: type.caption),
        ),
      ),
    );
  }
}
