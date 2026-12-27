import 'package:bloc/bloc.dart';
import 'package:flutter/widgets.dart';
import 'package:kit/kit.dart';
import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';

import '../amounts.dart';
import '../l10n/app_localizations.dart';
import '../workspace.dart';

typedef InvitePresentation = ({
  KitGroupInvite pass,
  String summary,
  MemberId? targetMemberId,
});

final class InviteCubit extends Cubit<InvitePresentation?> {
  InviteCubit(this.workspace, this.group, {BagatelleLocalizations? l10n})
    : _l10n = l10n ?? lookupBagatelleLocalizations(const Locale('fr')),
      super(null);
  final GroupWorkspace workspace;
  final GroupId group;
  final BagatelleLocalizations _l10n;
  int _selection = 0;

  Future<void> load(
    Pocket pocket, {
    MemberId? targetMemberId,
    BitcoinUnit bitcoinUnit = BitcoinUnit.sats,
  }) async {
    final selection = ++_selection;
    if (!isClosed) emit(null);
    final link = await workspace.inviteLink(
      group,
      targetMemberId: targetMemberId,
    );
    final pass = KitGroupInvite(
      KitGroupInvite.allowsOrigin(link)
          ? link
          : Uri.https('bagatelle.app', '/').replace(fragment: link.fragment),
    );
    final projection = await workspace.project(group);
    final names = await workspace.names(group);
    final title = (await workspace.ledger.readLocalGroup(group))!.localTitle;
    final summary = formatGroupSummary(
      title,
      pocket,
      projection,
      names,
      bitcoinUnit: bitcoinUnit,
      l10n: _l10n,
    );
    if (!isClosed && selection == _selection) {
      emit((pass: pass, summary: summary, targetMemberId: targetMemberId));
    }
  }
}

String formatGroupSummary(
  String title,
  Pocket pocket,
  GroupProjection projection,
  Map<MemberId, String> names, {
  BitcoinUnit bitcoinUnit = BitcoinUnit.sats,
  BagatelleLocalizations? l10n,
}) {
  final t = l10n ?? lookupBagatelleLocalizations(const Locale('fr'));
  // Users control local labels; omit pasted invite URLs from shareable text.
  String safe(String input) => input
      .replaceAll(
        RegExp(r'\S*(?:bagatelle=v1\.|/join/v1\.)\S*', caseSensitive: false),
        '…',
      )
      .replaceAll(RegExp(r'[\r\n]'), ' ');
  String name(MemberId id) => safe(names[id] ?? id.value);
  final shares =
      projection.stayShareByPocket[pocket] ?? const <MemberId, BigInt>{};
  final total = shares.values.fold(BigInt.zero, (sum, part) => sum + part);
  final transfers = projection.simplifyPocketDebts(pocket);
  String amount(BigInt value, {bool signed = false}) => localizedAmountText(
    kitAmount(value, pocket, signed: signed),
    bitcoinUnit,
    t,
  );
  return [
    safe(title),
    t.groupSummaryTotal(amount(total)),
    t.balancesHeading,
    for (final item
        in (projection.netBalancesByPocket[pocket] ??
                const <MemberId, BigInt>{})
            .entries)
      t.summaryMemberBalance(name(item.key), amount(item.value, signed: true)),
    t.repaymentsHeading,
    if (transfers.isEmpty) t.noRepaymentsPlanned,
    for (final item in transfers)
      t.summaryRepayment(
        name(item.debtorId),
        name(item.creditorId),
        amount(item.amount),
      ),
  ].join('\n');
}
