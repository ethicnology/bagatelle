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
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: KitTextControl(
                                groupName,
                                label: strings.groupSwitcherLabel(groupName),
                                alignment: Alignment.centerLeft,
                                size: 19,
                                onTap: onOpenGroups,
                                trailing: const KitChevronIcon(),
                              ),
                            ),
                            if (onExitPrototype case final exit?)
                              KitTextControl(strings.exitDemo, onTap: exit),
                            KitTextControl(
                              '···',
                              label: strings.menu,
                              size: 24,
                              onTap: onOpenMenu,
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
                    if (!wide)
                      KitBottomCommandBar(
                        activeTab: activeTab,
                        onTabChanged: onTabChanged,
                        onAddExpense: onAddExpense,
                      ),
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
            padding: const EdgeInsets.symmetric(horizontal: 12),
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
                        Flexible(child: _tab(KitTab.expenses, strings.expensesTab)),
                        Flexible(child: _tab(KitTab.balances, strings.balancesTab)),
                      ],
                    ),
                  ),
                ),
                SizedBox.square(
                  dimension: 48,
                  child: KitControl(
                    label: strings.addExpenseLabel,
                    primary: true,
                    onTap: onAddExpense,
                    child: CustomPaint(
                      size: const Size.square(22),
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
      ..strokeWidth = 3;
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
    this.durability,
    this.onToggleTheme,
  });

  final List<KitPocket> pockets;
  final KitPocket active;
  final ValueChanged<KitPocket> onChanged;
  final VoidCallback? onToggleBitcoinUnit;
  final DurabilityState? durability;
  final VoidCallback? onToggleTheme;

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final bitcoinUnit = KitTheme.bitcoinUnitOf(context);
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
        if (durability case final state?) KitDurabilityPill(state: state),
        if (onToggleTheme case final toggle?)
          KitTextControl(
            type.colors.isOled ? 'OLED' : 'Paper',
            label: type.colors.isOled
                ? KitTheme.stringsOf(context).switchToPaperTheme
                : KitTheme.stringsOf(context).switchToOledTheme,
            onTap: toggle,
          ),
      ],
    );
  }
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
