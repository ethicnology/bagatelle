part of '../group_screen.dart';

extension _SettingsView on _GroupScreenState {
  Future<void> _settingsSheet(BuildContext context, _GroupData data) async {
    final group = data.local.groupId;
    await _listSheet<void>(
      context,
      'Réglages',
      (sheet) => [
        StreamBuilder<GroupSettingsState>(
          stream: _settings.stream,
          initialData: _settings.state,
          builder: (context, snapshot) {
            final current = snapshot.data ?? _settings.state;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                KitTextControl(
                  current.brightness == KitBrightness.oled
                      ? 'Activer Bauhaus Paper'
                      : 'Activer OLED',
                  onTap: _settings.toggleTheme,
                ),
                KitTextControl(
                  'Unité Bitcoin',
                  label:
                      'Unité Bitcoin : ${current.bitcoinUnit == BitcoinUnit.btc ? 'BTC' : 'sats'}',
                  trailing: const KitPocketLabel(KitPocket.sats),
                  onTap: _settings.toggleBitcoinUnit,
                ),
              ],
            );
          },
        ),
        KitDurabilityPill(state: data.durability),
        if (_canWrite)
          KitTextControl(
            'Participants (ajouter / renommer)',
            onTap: () {
              Navigator.pop(sheet);
              unawaited(_participantSettings(context, data));
            },
          ),
        KitTextControl(
          'Inviter des amis',
          onTap: () {
            Navigator.pop(sheet);
            unawaited(_inviteSheet(context, data, _expensesPocket!));
          },
        ),
        if (_timeTravel(data) case final card?) ...[
          KitTextControl(
            'Et si gardé en BTC',
            label: 'Et si gardé en bitcoin ?',
            trailing: const KitBitcoinGlyph(fontSize: 18),
            onTap: () {
              Navigator.pop(sheet);
              unawaited(
                _listSheet<void>(
                  context,
                  'Et si gardé en bitcoin ?',
                  (_) => [card],
                ),
              );
            },
          ),
        ],
        KitTextControl(
          'Avancé : Relais & Clés',
          onTap: () {
            Navigator.pop(sheet);
            unawaited(_advancedSettings(context, group));
          },
        ),
        KitTextControl(
          'Synchroniser',
          onTap: () {
            Navigator.pop(sheet);
            if (widget.insecureBrowser) {
              _feedback(_GroupScreenState._insecureNotice);
              return;
            }
            unawaited(
              _act(() async {
                final relayUrls = await workspace.relays(group);
                final result = await workspace.synchronize(group, force: true);
                _feedback(
                  relayUrls.isEmpty
                      ? 'Aucun relais configuré.'
                      : 'Synchronisation : ${switch (result.name) {
                          'advertised' => 'publication acceptée',
                          'deferred' => 'publication différée',
                          'noRelayAccepted' => 'aucun relais n’a accepté la publication',
                          _ => 'à jour',
                        }}.',
                );
              }),
            );
          },
        ),
        KitTextControl(
          'Exporter .bagatelle',
          onTap: () {
            final origin = _shareOrigin(sheet);
            Navigator.pop(sheet);
            if (widget.insecureBrowser) {
              _feedback(_GroupScreenState._insecureNotice);
              return;
            }
            unawaited(
              _act(() async {
                final backup = await _settings.export(group);
                if (await io.saveBackup(backup.bytes, origin)) {
                  await _settings.markSaved(group, backup.frontier);
                  await _refresh();
                  _feedback('Sauvegarde .bagatelle exportée.');
                }
              }),
            );
          },
        ),
        KitTextControl(
          'Importer .bagatelle',
          onTap: () {
            Navigator.pop(sheet);
            unawaited(
              _act(() async {
                final bytes = await io.openBackup();
                if (bytes != null) {
                  await _settings.merge(group, bytes);
                  _feedback('Sauvegarde fusionnée.');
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
    final member = await _listSheet<Object>(
      context,
      'Participants',
      (sheet) => [
        KitTextControl(
          '+ Ajouter un participant',
          primary: true,
          onTap: () => Navigator.pop(sheet, 'add'),
        ),
        for (final id in data.projection.members.keys)
          KitTextControl(
            'Renommer ${_name(id)}',
            onTap: () => Navigator.pop(sheet, id),
          ),
      ],
    );
    if (!context.mounted || member == null) return;
    final name = await _sheet<String>(
      context,
      (_) => _TextForm(
        heading: member == 'add'
            ? 'Ajouter un participant'
            : 'Renommer le participant',
        label: 'Prénom',
        initial: member is MemberId ? _name(member) : '',
        action: 'Enregistrer',
        autofocus: true,
      ),
    );
    if (name == null) return;
    final group = data.local.groupId;
    await _act(
      () async {
        if (member is MemberId) {
          await workspace.renameMember(group, member, name);
        } else {
          await workspace.addOpenMember(group, name);
        }
      },
      done: member is MemberId ? 'Participant renommé.' : 'Participant ajouté.',
    );
  }

  Future<void> _advancedSettings(BuildContext context, GroupId group) async {
    final action = await _listSheet<String>(
      context,
      'Relais & Clés',
      (sheet) => [
        KitTextControl(
          'Relais Nostr',
          onTap: () => Navigator.pop(sheet, 'relays'),
        ),
        KitTextControl(
          'Clé publique de ma place',
          onTap: () => Navigator.pop(sheet, 'key'),
        ),
        KitTextControl(
          'Autoriser une place',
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
        }, done: 'Clé publique copiée.');
      case 'authorize':
        await _authorizeSheet(context, group);
    }
  }

  Future<void> _authorizeSheet(BuildContext context, GroupId group) async {
    final value = await _textSheet(
      context,
      'Autoriser une place',
      'Identifiant m0… et clé publique',
      'Autoriser',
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
    }, done: 'Place autorisée.');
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
    _feedback('Relais enregistrés.');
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
          _error =
              'Saisissez jusqu’à huit adresses de relais valides en wss://.';
        });
      }
    } on Object {
      if (mounted) {
        setState(() => _error = 'Impossible d’enregistrer les relais.');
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
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          KitSheetHeader(
            title: 'Relais Nostr',
            onDismiss: () => Navigator.pop(context),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: KitTextInput(
              controller: _controller,
              label: 'Adresses wss:// séparées par des virgules',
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
            'Enregistrer les relais',
            primary: true,
            onTap: _saving ? null : () => unawaited(_submit()),
          ),
        ],
      ),
    ),
  );
}
