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
      await _protectedInviteSheet<void>(
        context,
        (sheet) => SizedBox(
          height: MediaQuery.sizeOf(sheet).height * .90,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KitSheetHeader(
                title: t.inviteFriends,
                onBack: () => Navigator.pop(sheet),
                onDismiss: () => Navigator.pop(sheet),
              ),
              Expanded(
                child: _SheetLoad<List<MemberId>>(
                  loading: t.preparingInvitation,
                  error: t.invitePreparationError,
                  load: () async {
                    final targets = await workspace.inviteTargets(
                      data.local.groupId,
                    );
                    if (!cubit.isClosed) {
                      await cubit.load(
                        pocket,
                        bitcoinUnit: _settings.state.bitcoinUnit,
                      );
                    }
                    return targets;
                  },
                  ready: (targets) => LayoutBuilder(
                    builder: (context, viewport) => StatefulBuilder(
                      builder: (context, update) =>
                          BlocBuilder<InviteCubit, InvitePresentation?>(
                            bloc: cubit,
                            builder: (_, invite) {
                              final controls = Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    data.local.localTitle,
                                    style: KitTheme.typeOf(context).caption,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(t.inviteReadAccess),
                                  const SizedBox(height: 12),
                                  if (targets.isNotEmpty)
                                    KitTextControl(
                                      t.advanced,
                                      trailing: KitChevronIcon(up: advanced),
                                      onTap: () =>
                                          update(() => advanced = !advanced),
                                    ),
                                  if (advanced)
                                    Wrap(
                                      spacing: 8,
                                      children: [
                                        for (final member in [...targets, null])
                                          KitTextControl(
                                            member == null
                                                ? t.groupLink
                                                : t.reservedGroupLink(
                                                    data.names[member] ??
                                                        member.value,
                                                  ),
                                            selected:
                                                invite != null &&
                                                invite.targetMemberId == member,
                                            onTap: () async {
                                              final request = ++selection;
                                              update(
                                                () => selectionError = null,
                                              );
                                              try {
                                                await cubit.load(
                                                  pocket,
                                                  targetMemberId: member,
                                                  bitcoinUnit: _settings
                                                      .state
                                                      .bitcoinUnit,
                                                );
                                              } on Object {
                                                if (context.mounted &&
                                                    request == selection) {
                                                  update(
                                                    () => selectionError = t
                                                        .invitePreparationRetry,
                                                  );
                                                }
                                              }
                                            },
                                          ),
                                      ],
                                    ),
                                  if (selectionError case final error?)
                                    Semantics(
                                      liveRegion: true,
                                      child: Text(error),
                                    )
                                  else if (invite == null)
                                    _SheetActivity(t.preparingInvitation),
                                ],
                              );
                              return ListView(
                                padding: const EdgeInsets.only(bottom: 16),
                                children: [
                                  if (invite == null)
                                    Padding(
                                      padding: const EdgeInsets.all(16),
                                      child: controls,
                                    )
                                  else
                                    KitInvitePass(
                                      group: data.local.localTitle,
                                      invite: invite.pass,
                                      compact: true,
                                      qrMaxHeight: viewport.maxHeight,
                                      beforeActions: controls,
                                      onCopyLink: (uri) {
                                        if (cubit.state != invite) return;
                                        unawaited(
                                          _act(
                                            () => io.copySensitive(
                                              uri.toString(),
                                            ),
                                            done: t.invitationLinkCopied,
                                          ),
                                        );
                                      },
                                      summary: invite.summary,
                                      onShareSummary: (summary) {
                                        if (cubit.state != invite) return;
                                        unawaited(
                                          _act(() async {
                                            if (await io.shareSummary(
                                              summary,
                                              _shareOrigin(sheet),
                                            )) {
                                              if (sheet.mounted) {
                                                Navigator.pop(sheet);
                                              }
                                              _feedback(t.summaryCopied);
                                            }
                                          }),
                                        );
                                      },
                                    ),
                                ],
                              );
                            },
                          ),
                    ),
                  ),
                ),
              ),
              BlocBuilder<InviteCubit, InvitePresentation?>(
                bloc: cubit,
                builder: (context, invite) => Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: KitTextControl(
                    invite?.targetMemberId == null
                        ? t.shareGroupLink
                        : t.shareReservedLink,
                    primary: true,
                    onTap: invite == null
                        ? null
                        : () {
                            if (cubit.state != invite) return;
                            unawaited(
                              _act(
                                () => io.share(
                                  invite.pass.link.toString(),
                                  _shareOrigin(context),
                                ),
                              ),
                            );
                          },
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    } on Object {
      _feedback(t.invitePreparationError);
    } finally {
      await cubit.close();
    }
  }
}
