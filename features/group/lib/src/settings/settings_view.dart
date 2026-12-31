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

  Widget _satsHint(BuildContext context) => ValueListenableBuilder(
    valueListenable: _satsHintDismissed,
    builder: (context, dismissed, _) {
      if (dismissed || KitTheme.bitcoinUnitOf(context) != BitcoinUnit.sats) {
        return const SizedBox.shrink();
      }
      final t = _l10n(context);
      return Row(
        children: [
          Expanded(
            child: Text(
              t.satsExplanation,
              style: KitTheme.typeOf(context).caption,
            ),
          ),
          KitTextControl(
            '×',
            label: t.dismissSatsExplanation,
            onTap: () => _satsHintDismissed.value = true,
          ),
        ],
      );
    },
  );

  String _shareLabel(BagatelleLocalizations t, GroupShareState state) =>
      switch (state) {
        GroupShareState.unsharedLocalWrites => _unsharedLabel(t),
        GroupShareState.noUnsharedLocalWrites => t.groupShareNoPending,
        GroupShareState.noRelayConfigured => t.noRelaysConfigured,
        GroupShareState.temporarySession => t.groupShareTemporary,
        GroupShareState.unknown => t.groupShareUnknown,
      };

  String _unsharedLabel(BagatelleLocalizations t) =>
      !kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS)
      ? t.groupShareUnshared
      : t.groupShareUnsharedDevice;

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
          KitSummaryRow(
            title: label,
            selected: _settings.state.languageCode == code,
            onTap: () {
              _settings.setLanguageCode(code);
              Navigator.pop(sheet);
            },
          ),
      ],
      navigationPage: true,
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
            final type = KitTheme.typeOf(context);
            final unitName = current.bitcoinUnit == BitcoinUnit.btc
                ? 'BTC'
                : 'sats';
            final langName = _languageName(st, current.languageCode);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(st.settingsDisplay, style: type.caption),
                KitSummaryRow(
                  title: st.settingsAppearance,
                  value: Text(
                    current.brightness == KitBrightness.oled
                        ? 'OLED'
                        : 'Bauhaus Paper',
                    style: type.caption,
                  ),
                  spokenValue: current.brightness == KitBrightness.oled
                      ? 'OLED'
                      : 'Bauhaus Paper',
                  onTap: _settings.toggleTheme,
                ),
                KitSummaryRow(
                  title: st.bitcoinUnit,
                  value: Text(unitName, style: type.caption),
                  spokenValue: unitName,
                  onTap: _settings.toggleBitcoinUnit,
                ),
                KitSummaryRow(
                  title: st.language,
                  spokenValue: langName,
                  value: Text(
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
        const SizedBox(height: 12),
        Text(t.settingsGroupAndData, style: KitTheme.typeOf(sheet).caption),
        if (_canWrite)
          KitSummaryRow(
            title: t.groupParticipantsSection,
            value: Text(
              '${data.projection.members.length}',
              style: KitTheme.typeOf(sheet).caption,
            ),
            spokenValue: '${data.projection.members.length}',
            onTap: () {
              Navigator.pop(sheet);
              unawaited(_participantSettings(context, data));
            },
          ),
        KitSummaryRow(
          title: t.inviteFriends,
          onTap: () {
            Navigator.pop(sheet);
            unawaited(_inviteSheet(context, data, _expensesPocket!));
          },
        ),
        KitSummaryRow.labelValue(
          title: t.groupAccountingSection,
          value:
              data.created.accountingPolicy == AccountingPolicy.satsStandardAtT0
              ? t.groupAllInBitcoin
              : t.groupKeepFiatAndBitcoin(
                  data.created.defaultFiatCurrency.code,
                ),
          onTap: () {
            Navigator.pop(sheet);
            unawaited(
              _listSheet<void>(
                context,
                t.groupAccountingSection,
                (_) => [
                  Text(
                    data.created.accountingPolicy ==
                            AccountingPolicy.satsStandardAtT0
                        ? t.satsStandardAtT0
                        : t.groupFiatPolicyExplanation,
                  ),
                ],
                navigationPage: true,
              ),
            );
          },
        ),
        Builder(
          builder: (context) {
            final storage = KitDurabilityPill.describe(
              context,
              data.durability,
            );
            return KitSummaryRow.labelValue(
              title: _l10n(context).settingsStorage,
              value: storage.label,
              hint: storage.hint,
            );
          },
        ),
        ValueListenableBuilder(
          valueListenable: _shareStatus,
          builder: (context, status, _) {
            final t = _l10n(context);
            final state = status.$1 == group
                ? status.$2
                : GroupShareState.unknown;
            return KitSummaryRow.labelValue(
              title: t.settingsSharing,
              value: _shareLabel(t, state),
              liveRegion: true,
            );
          },
        ),
        if (_timeTravel(data) case final card?) ...[
          KitTextControl(
            t.timeTravelShort,
            label: t.timeTravelQuestion,
            onTap: () {
              Navigator.pop(sheet);
              unawaited(
                _listSheet<void>(context, t.timeTravelQuestion, (_) => [card]),
              );
            },
          ),
        ],
        KitSummaryRow(
          title: t.settingsTechnical,
          onTap: () {
            Navigator.pop(sheet);
            unawaited(_advancedSettings(context, group));
          },
        ),
        KitSummaryRow(
          title: t.synchronize,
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
                      : result == PublishResult.unchanged
                      ? _shareLabel(lt, await workspace.shareState(group))
                      : lt.syncStatus(switch (result.name) {
                          'advertised' => lt.syncAccepted,
                          'deferred' => lt.syncDeferred,
                          'noRelayAccepted' => lt.syncRejected,
                          _ => lt.groupShareUnknown,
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
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 12),
          child: Text(
            t.backupExportHint,
            style: KitTheme.typeOf(sheet).caption,
          ),
        ),
        KitTextControl(
          t.importBackup,
          onTap: workspace.groupDegraded(group)
              ? null
              : () {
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
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 12),
          child: Text(
            t.backupImportHint,
            style: KitTheme.typeOf(sheet).caption,
          ),
        ),
      ],
      navigationPage: true,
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
            t.renameParticipant(data.names[id] ?? id.value),
            onTap: () => Navigator.pop(sheet, id),
          ),
      ],
    );
    if (!context.mounted || member == null || _group != data.local.groupId) {
      return;
    }
    final name = await _sheet<String>(
      context,
      (_) => _TextForm(
        heading: member == 'add'
            ? t.addParticipantLabel
            : t.renameParticipantTitle,
        label: t.firstNameLabel,
        initial: member is MemberId ? data.names[member] ?? member.value : '',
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
      t.settingsTechnical,
      (sheet) => [
        KitSummaryRow(
          title: t.nostrRelays,
          onTap: () => Navigator.pop(sheet, 'relays'),
        ),
        KitSummaryRow(
          title: t.mySeatPublicKey,
          onTap: () => Navigator.pop(sheet, 'key'),
        ),
        KitSummaryRow(
          title: t.authorizeSeat,
          onTap: () => Navigator.pop(sheet, 'authorize'),
        ),
      ],
      navigationPage: true,
    );
    if (!context.mounted) return;
    switch (action) {
      case 'relays':
        final urls = await workspace.relays(group);
        if (context.mounted) await _relaySheet(context, group, urls);
      case 'key':
        await _act(() async {
          final member = await workspace.boundMember(
            group,
            await workspace.project(group),
          );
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
