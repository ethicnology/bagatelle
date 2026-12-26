part of '../group_screen.dart';

extension _InviteView on _GroupScreenState {
  Future<void> _inviteSheet(
    BuildContext context,
    _GroupData data,
    Pocket pocket,
  ) async {
    final cubit = InviteCubit(workspace, data.local.groupId);
    String? selectionError;
    var selection = 0;
    var advanced = false;
    try {
      await _listSheet<void>(
        context,
        'Inviter des amis',
        (sheet) => [
          _SheetLoad<List<MemberId>>(
            loading: 'Préparation de l’invitation…',
            error: 'Impossible de préparer cette invitation.',
            load: () async {
              final targets = await workspace.inviteTargets(data.local.groupId);
              if (!cubit.isClosed) {
                await cubit.load(pocket);
              }
              return targets;
            },
            ready: (targets) => StatefulBuilder(
              builder: (context, update) =>
                  BlocBuilder<InviteCubit, InvitePresentation?>(
                    bloc: cubit,
                    builder: (_, invite) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (targets.isNotEmpty)
                          KitTextControl(
                            'Avancé',
                            trailing: KitChevronIcon(up: advanced),
                            onTap: () => update(() => advanced = !advanced),
                          ),
                        if (advanced)
                          Wrap(
                            spacing: 8,
                            children: [
                              for (final member in [...targets, null])
                                KitTextControl(
                                  member == null
                                      ? 'Lien du groupe'
                                      : 'Lien réservé · ${_name(member)}',
                                  selected:
                                      invite != null &&
                                      invite.targetMemberId == member,
                                  onTap: () async {
                                    final request = ++selection;
                                    update(() => selectionError = null);
                                    try {
                                      await cubit.load(
                                        pocket,
                                        targetMemberId: member,
                                      );
                                    } on Object {
                                      if (context.mounted &&
                                          request == selection) {
                                        update(
                                          () => selectionError = 'Impossible de préparer cette invitation. Réessaie.',
                                        );
                                      }
                                    }
                                  },
                                ),
                            ],
                          ),
                        if (selectionError case final error?)
                          Semantics(liveRegion: true, child: Text(error))
                        else if (invite == null)
                          const _SheetActivity('Préparation de l’invitation…'),
                        if (invite != null) ...[
                          KitTextControl(
                            invite.targetMemberId == null
                                ? 'Partager le lien du groupe'
                                : 'Partager le lien réservé',
                            primary: true,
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
                          ),
                          KitTextControl(
                            'Partager un récapitulatif texte',
                            onTap: () => unawaited(
                              _act(() async {
                                if (await io.shareSummary(
                                  invite.summary,
                                  _shareOrigin(sheet),
                                )) {
                                  if (sheet.mounted) Navigator.pop(sheet);
                                  _feedback(
                                    'Résumé copié dans le presse-papiers',
                                  );
                                }
                              }),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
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
