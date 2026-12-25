import 'package:bloc/bloc.dart';
import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';

import '../amounts.dart';
import '../workspace.dart';

typedef InvitePresentation = ({Uri link, String summary});

final class InviteCubit extends Cubit<InvitePresentation?> {
  InviteCubit(this.workspace, this.group) : super(null);
  final GroupWorkspace workspace;
  final GroupId group;

  Future<void> load(Pocket pocket) async {
    final link = await workspace.inviteLink(group);
    final projection = await workspace.ledger.project(group);
    final names = await workspace.names(group);
    final title = (await workspace.ledger.readLocalGroup(group))!.localTitle;
    final summary = formatGroupSummary(title, pocket, projection, names);
    if (!isClosed) emit((link: link, summary: summary));
  }
}

String formatGroupSummary(
  String title,
  Pocket pocket,
  GroupProjection projection,
  Map<MemberId, String> names,
) {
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
    'Total du groupe : ${kitAmount(total, pocket).plainText}',
    'Soldes :',
    for (final item
        in (projection.netBalancesByPocket[pocket] ??
                const <MemberId, BigInt>{})
            .entries)
      '${name(item.key)} : ${kitAmount(item.value, pocket, signed: true).plainText}',
    'Remboursements :',
    if (transfers.isEmpty) 'Aucun remboursement à prévoir.',
    for (final item in transfers)
      '${name(item.debtorId)} → ${name(item.creditorId)} : ${kitAmount(item.amount, pocket).plainText}',
  ].join('\n');
}
