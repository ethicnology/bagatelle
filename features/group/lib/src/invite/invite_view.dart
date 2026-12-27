part of '../group_screen.dart';

extension _InviteView on _GroupScreenState {
  Future<void> _inviteSheet(
    BuildContext context,
    _GroupData data,
    Pocket pocket,
  ) async {
    final t = _l10n(context);
    final cubit = InviteCubit(workspace, data.local.groupId, l10n: t);
    String? selectionError;
    var selection = 0;
    var advanced = false;
    try {
      await _listSheet<void>(
        context,
        t.inviteFriends,
        (sheet) => [
          _SheetLoad<List<MemberId>>(
            loading: t.preparingInvitation,
            error: t.invitePreparationError,
            load: () async {
              final targets = await workspace.inviteTargets(data.local.groupId);
              if (!cubit.isClosed) {
                await cubit.load(
                  pocket,
                  bitcoinUnit: _settings.state.bitcoinUnit,
                );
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
                            t.advanced,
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
                                      ? t.groupLink
                                      : t.reservedGroupLink(_name(member)),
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
                                        bitcoinUnit:
                                            _settings.state.bitcoinUnit,
                                      );
                                    } on Object {
                                      if (context.mounted &&
                                          request == selection) {
                                        update(
                                          () => selectionError =
                                              t.invitePreparationRetry,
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
                          _SheetActivity(t.preparingInvitation),
                        if (invite != null) ...[
                          KitTextControl(
                            invite.targetMemberId == null
                                ? t.shareGroupLink
                                : t.shareReservedLink,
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
                                  done: t.invitationLinkCopied,
                                ),
                              );
                            },
                            summary: invite.summary,
                          ),
                          KitTextControl(
                            t.shareTextSummary,
                            onTap: () => unawaited(
                              _act(() async {
                                if (await io.shareSummary(
                                  invite.summary,
                                  _shareOrigin(sheet),
                                )) {
                                  if (sheet.mounted) Navigator.pop(sheet);
                                  _feedback(t.summaryCopied);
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
      _feedback(t.invitePreparationError);
    } finally {
      await cubit.close();
    }
  }
}
