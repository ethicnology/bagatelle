part of '../group_screen.dart';

extension _InviteView on _GroupScreenState {
  Future<void> _inviteSheet(
    BuildContext context,
    _GroupData data,
    Pocket pocket,
  ) async {
    final cubit = InviteCubit(workspace, data.local.groupId);
    try {
      final targets = await workspace.inviteTargets(data.local.groupId);
      await cubit.load(pocket, targetMemberId: targets.firstOrNull);
      if (!context.mounted) return;
      await _listSheet<void>(
        context,
        'Inviter des amis',
        (sheet) => [
          BlocBuilder<InviteCubit, InvitePresentation?>(
            bloc: cubit,
            builder: (_, invite) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  children: [
                    for (final member in [...targets, null])
                      KitTextControl(
                        member == null ? 'Nouveau membre' : _name(member),
                        selected:
                            invite != null && invite.targetMemberId == member,
                        onTap: () => unawaited(
                          _act(
                            () => cubit.load(pocket, targetMemberId: member),
                          ),
                        ),
                      ),
                  ],
                ),
                if (invite != null) ...[
                  KitInvitePass(
                    group: data.local.localTitle,
                    invite: invite.pass,
                    onCopyLink: (uri) {
                      if (cubit.state != invite) return;
                      unawaited(
                        _act(
                          () => io.copy(uri.toString()),
                          done: 'Lien d’invitation copié.',
                        ),
                      );
                    },
                    summary: invite.summary,
                    onShareSummary: (summary) => unawaited(
                      _act(() async {
                        if (await io.shareSummary(
                          summary,
                          _shareOrigin(sheet),
                        )) {
                          if (sheet.mounted) Navigator.pop(sheet);
                          _feedback('Résumé copié dans le presse-papiers');
                        }
                      }),
                    ),
                  ),
                  KitTextControl(
                    'Partager le lien d’invitation',
                    onTap: () {
                      if (cubit.state != invite) return;
                      unawaited(
                        _act(
                          () => io.share(
                            invite.pass.link.toString(),
                            _shareOrigin(sheet),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ],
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
