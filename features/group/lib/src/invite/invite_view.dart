part of '../group_screen.dart';

extension _InviteView on _GroupScreenState {
  Future<void> _inviteSheet(
    BuildContext context,
    _GroupData data,
    Pocket pocket,
  ) async {
    final cubit = InviteCubit(workspace, data.local.groupId);
    try {
      await cubit.load(pocket);
      if (!context.mounted) return;
      final invite = cubit.state!;
      await _listSheet<void>(
        context,
        'Inviter des amis',
        (sheet) => [
          KitInvitePass(
            group: data.local.localTitle,
            invite: KitGroupInvite(invite.link),
            onCopyLink: (uri) => unawaited(
              _act(
                () => io.copy(uri.toString()),
                done: 'Lien d’invitation copié.',
              ),
            ),
            summary: invite.summary,
            onShareSummary: (summary) =>
                unawaited(_act(() => io.share(summary, _shareOrigin(sheet)))),
          ),
          KitTextControl(
            'Partager le lien d’invitation',
            onTap: () => unawaited(
              _act(() => io.share(invite.link.toString(), _shareOrigin(sheet))),
            ),
          ),
        ],
      );
    } on Object {
      _feedback('Impossible de préparer cette invitation.');
    } finally {
      await cubit.close();
    }
  }
}
