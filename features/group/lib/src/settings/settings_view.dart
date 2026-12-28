part of '../group_screen.dart';

extension _SettingsView on _GroupScreenState {
  String _languageName(BagatelleLocalizations t, String? code) =>
      switch (code) {
        'fr' => t.languageFrench,
        'es' => t.languageSpanish,
        'ru' => t.languageRussian,
        'uk' => t.languageUkrainian,
        'hy' => t.languageArmenian,
        'en' => t.languageEnglish,
        _ => t.languageSystem,
      };

  Future<void> _languageSheet(BuildContext context) async {
    final t = _l10n(context);
    final options = <(String?, String)>[
      (null, t.languageSystem),
      ('fr', t.languageFrench),
      ('es', t.languageSpanish),
      ('ru', t.languageRussian),
      ('uk', t.languageUkrainian),
      ('hy', t.languageArmenian),
      ('en', t.languageEnglish),
    ];
    await _listSheet<void>(
      context,
      t.language,
      (sheet) => [
        for (final (code, label) in options)
          KitTextControl(
            label,
            primary: _settings.state.languageCode == code,
            onTap: () {
              _settings.setLanguageCode(code);
              Navigator.pop(sheet);
            },
          ),
      ],
    );
  }

  Future<void> _settingsSheet(BuildContext context, _GroupData data) async {
    final group = data.local.groupId;
    final t = _l10n(context);
    await _listSheet<void>(
      context,
      t.settings,
      (sheet) => [
        StreamBuilder<GroupSettingsState>(
          stream: _settings.stream,
          initialData: _settings.state,
          builder: (context, snapshot) {
            final current = snapshot.data ?? _settings.state;
            final st = _l10n(context);
            final unitName = current.bitcoinUnit == BitcoinUnit.btc
                ? 'BTC'
                : 'sats';
            final langName = _languageName(st, current.languageCode);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                KitTextControl(
                  current.brightness == KitBrightness.oled
                      ? st.enableBauhausPaper
                      : st.enableOled,
                  onTap: _settings.toggleTheme,
                ),
                KitTextControl(
                  st.bitcoinUnit,
                  label: st.bitcoinUnitValue(unitName),
                  trailing: const KitPocketLabel(KitPocket.sats),
                  onTap: _settings.toggleBitcoinUnit,
                ),
                KitTextControl(
                  st.language,
                  label: '${st.language} : $langName',
                  trailing: Text(
                    langName,
                    style: KitTheme.typeOf(context).caption,
                  ),
                  onTap: () {
                    Navigator.pop(sheet);
                    unawaited(_languageSheet(context));
                  },
                ),
              ],
            );
          },
        ),
        KitDurabilityPill(state: data.durability),
        ValueListenableBuilder(
          valueListenable: _shareStatus,
          builder: (context, status, _) {
            final t = _l10n(context);
            final state = status.$1 == group
                ? status.$2
                : GroupShareState.unknown;
            final label = switch (state) {
              GroupShareState.unsharedLocalWrites => t.groupShareUnshared,
              GroupShareState.noUnsharedLocalWrites => t.groupShareNoPending,
              GroupShareState.noRelayConfigured => t.noRelaysConfigured,
              GroupShareState.temporarySession => t.groupShareTemporary,
              GroupShareState.unknown => t.groupShareUnknown,
            };
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Semantics(liveRegion: true, child: Text(label)),
            );
          },
        ),
        if (_canWrite)
          KitTextControl(
            t.participantsAddRename,
            onTap: () {
              Navigator.pop(sheet);
              unawaited(_participantSettings(context, data));
            },
          ),
        KitTextControl(
          t.inviteFriends,
          onTap: () {
            Navigator.pop(sheet);
            unawaited(_inviteSheet(context, data, _expensesPocket!));
          },
        ),
        if (_timeTravel(data) case final card?) ...[
          KitTextControl(
            t.timeTravelShort,
            label: t.timeTravelQuestion,
            trailing: const KitBitcoinGlyph(fontSize: 18),
            onTap: () {
              Navigator.pop(sheet);
              unawaited(
                _listSheet<void>(context, t.timeTravelQuestion, (_) => [card]),
              );
            },
          ),
        ],
        KitTextControl(
          t.advancedRelaysKeys,
          onTap: () {
            Navigator.pop(sheet);
            unawaited(_advancedSettings(context, group));
          },
        ),
        KitTextControl(
          t.synchronize,
          onTap: () {
            Navigator.pop(sheet);
            if (widget.insecureBrowser) {
              _feedback(_t.insecureBrowserNotice);
              return;
            }
            unawaited(
              _act(() async {
                final relayUrls = await workspace.relays(group);
                final result = await workspace.synchronize(group, force: true);
                final lt = _t;
                _feedback(
                  relayUrls.isEmpty
                      ? lt.noRelaysConfigured
                      : lt.syncStatus(switch (result.name) {
                          'advertised' => lt.syncAccepted,
                          'deferred' => lt.syncDeferred,
                          'noRelayAccepted' => lt.syncRejected,
                          _ => lt.syncUpToDate,
                        }),
                );
              }),
            );
          },
        ),
        KitTextControl(
          t.exportBackup,
          onTap: () {
            final origin = _shareOrigin(sheet);
            Navigator.pop(sheet);
            if (widget.insecureBrowser) {
              _feedback(_t.insecureBrowserNotice);
              return;
            }
            unawaited(
              _act(() async {
                final backup = await _settings.export(group);
                final outcome = await io.saveBackup(
                  backup.bytes,
                  origin,
                  name: t.backupFileName,
                );
                if (outcome == BackupSaveOutcome.confirmedSaved) {
                  await _settings.markSaved(group, backup.frontier);
                  await _refresh();
                  _feedback(_t.backupExported);
                } else if (outcome == BackupSaveOutcome.handedOffUnconfirmed) {
                  _feedback(_t.backupHandedOff);
                }
              }),
            );
          },
        ),
        KitTextControl(
          t.importBackup,
          onTap: () {
            Navigator.pop(sheet);
            unawaited(
              _act(() async {
                final bytes = await io.openBackup();
                if (bytes != null) {
                  await _settings.merge(group, bytes);
                  _feedback(_t.backupMerged);
                }
              }),
            );
          },
        ),
      ],
    );
  }

  Future<void> _participantSettings(
    BuildContext context,
    _GroupData data,
  ) async {
    final t = _l10n(context);
    final member = await _listSheet<Object>(
      context,
      t.participantsLabel,
      (sheet) => [
        KitTextControl(
          t.addParticipantButton,
          primary: true,
          onTap: () => Navigator.pop(sheet, 'add'),
        ),
        for (final id in data.projection.members.keys)
          KitTextControl(
            t.renameParticipant(_name(id)),
            onTap: () => Navigator.pop(sheet, id),
          ),
      ],
    );
    if (!context.mounted || member == null) return;
    final name = await _sheet<String>(
      context,
      (_) => _TextForm(
        heading: member == 'add'
            ? t.addParticipantLabel
            : t.renameParticipantTitle,
        label: t.firstNameLabel,
        initial: member is MemberId ? _name(member) : '',
        action: t.saveAction,
        autofocus: true,
      ),
    );
    if (name == null) return;
    final group = data.local.groupId;
    await _act(() async {
      if (member is MemberId) {
        await workspace.renameMember(group, member, name);
      } else {
        await workspace.addOpenMember(group, name);
      }
    }, done: member is MemberId ? _t.participantRenamed : _t.participantAdded);
  }

  Future<void> _advancedSettings(BuildContext context, GroupId group) async {
    final t = _l10n(context);
    final action = await _listSheet<String>(
      context,
      t.relaysAndKeys,
      (sheet) => [
        KitTextControl(
          t.nostrRelays,
          onTap: () => Navigator.pop(sheet, 'relays'),
        ),
        KitTextControl(
          t.mySeatPublicKey,
          onTap: () => Navigator.pop(sheet, 'key'),
        ),
        KitTextControl(
          t.authorizeSeat,
          onTap: () => Navigator.pop(sheet, 'authorize'),
        ),
      ],
    );
    if (!context.mounted) return;
    switch (action) {
      case 'relays':
        final urls = await workspace.relays(group);
        if (context.mounted) await _relaySheet(context, group, urls);
      case 'key':
        await _act(() async {
          final member = await workspace.currentMember(group);
          if (member == null) throw StateError('Select a member first');
          final key = await workspace.memberPublicKey(group, member);
          await io.copy('${member.value} $key');
        }, done: _t.publicKeyCopied);
      case 'authorize':
        await _authorizeSheet(context, group);
    }
  }

  Future<void> _authorizeSheet(BuildContext context, GroupId group) async {
    final t = _l10n(context);
    final value = await _textSheet(
      context,
      t.authorizeSeat,
      t.memberIdPublicKeyLabel,
      t.authorizeAction,
    );
    if (value == null) return;
    await _act(() async {
      final parts = value.trim().split(RegExp(r'\s+'));
      if (parts.length < 2) {
        throw const FormatException('Expected member and key');
      }
      await workspace.authorizeMember(
        group,
        MemberId(parts[0]),
        parts[1],
        displayName: parts.length == 2 ? null : parts.skip(2).join(' '),
      );
    }, done: _t.seatAuthorized);
  }

  Future<void> _relaySheet(
    BuildContext context,
    GroupId group,
    List<Uri> relays,
  ) async {
    _feedback(null);
    final saved = await _sheet<bool>(
      context,
      (sheet) => _RelayForm(
        initial: relays,
        save: (urls) => workspace.configureRelays(group, urls),
      ),
    );
    if (saved != true) return;
    await _refresh();
    _feedback(_t.relaysSaved);
  }
}

class _RelayForm extends StatefulWidget {
  const _RelayForm({required this.initial, required this.save});
  final List<Uri> initial;
  final Future<void> Function(List<Uri>) save;

  @override
  State<_RelayForm> createState() => _RelayFormState();
}

class _RelayFormState extends State<_RelayForm> {
  late final _controller = TextEditingController(
    text: widget.initial.join(', '),
  );
  String? _error;
  bool _saving = false;

  Future<void> _submit() async {
    final t = _l10n(context);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.save([
        for (final part in _controller.text.split(RegExp(r'[\s,]+')))
          if (part.isNotEmpty) Uri.parse(part),
      ]);
      if (mounted) Navigator.pop(context, true);
    } on FormatException {
      if (mounted) {
        setState(() {
          _error = t.relayValidationError;
        });
      }
    } on Object {
      if (mounted) {
        setState(() => _error = t.relaySaveError);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = _l10n(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            KitSheetHeader(
              title: t.nostrRelays,
              onDismiss: () => Navigator.pop(context),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: KitTextInput(
                controller: _controller,
                label: t.relayAddressesLabel,
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
              ),
            ),
            if (_error case final error?)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Semantics(liveRegion: true, child: Text(error)),
              ),
            KitTextControl(
              t.saveRelays,
              primary: true,
              onTap: _saving ? null : () => unawaited(_submit()),
            ),
          ],
        ),
      ),
    );
  }
}
