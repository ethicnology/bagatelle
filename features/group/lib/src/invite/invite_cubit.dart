import 'package:bloc/bloc.dart';
import 'package:kit/kit.dart';
import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';

import '../amounts.dart';
import '../workspace.dart';

typedef InvitePresentation = ({
  KitGroupInvite pass,
  String summary,
  MemberId? targetMemberId,
});

final class InviteCubit extends Cubit<InvitePresentation?> {
  InviteCubit(this.workspace, this.group) : super(null);
  final GroupWorkspace workspace;
  final GroupId group;
  int _selection = 0;

  Future<void> load(Pocket pocket, {MemberId? targetMemberId}) async {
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
    final summary = formatGroupSummary(title, pocket, projection, names);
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
}) {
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
  return [
    safe(title),
    'Total du groupe : ${kitAmount(total, pocket).plainTextFor(bitcoinUnit)}',
    'Soldes :',
    for (final item
        in (projection.netBalancesByPocket[pocket] ??
                const <MemberId, BigInt>{})
            .entries)
      '${name(item.key)} : ${kitAmount(item.value, pocket, signed: true).plainTextFor(bitcoinUnit)}',
    'Remboursements :',
    if (transfers.isEmpty) 'Aucun remboursement à prévoir.',
    for (final item in transfers)
      '${name(item.debtorId)} → ${name(item.creditorId)} : ${kitAmount(item.amount, pocket).plainTextFor(bitcoinUnit)}',
  ].join('\n');
}
