part of '../group_screen.dart';

extension _SettingsView on _GroupScreenState {
  Future<void> _settingsSheet(BuildContext context, _GroupData data) async {
    final group = data.local.groupId;
    final relayUrls = await workspace.relays(group);
    if (!context.mounted) return;
    await _listSheet<void>(
      context,
      'Réglages',
      (sheet) => [
        StreamBuilder<KitBrightness>(
          stream: _settings.stream,
          initialData: _settings.state,
          builder: (context, snapshot) => KitTextControl(
            snapshot.data == KitBrightness.oled
                ? 'Activer Bauhaus Paper'
                : 'Activer OLED',
            onTap: _settings.toggleTheme,
          ),
        ),
        KitDurabilityPill(state: data.durability),
        KitTextControl(
          'Clé publique de ma place',
          onTap: () {
            Navigator.pop(sheet);
            unawaited(
              _act(
                () async {
                  final member = await workspace.currentMember(group);
                  if (member == null) throw StateError('Select a member first');
                  final key = await workspace.memberPublicKey(group, member);
                  await io.copy('${member.value} $key');
                },
                done: 'Clé publique copiée. Envoie-la au créateur pour confirmer les règlements.',
              ),
            );
          },
        ),
        KitTextControl(
          'Autoriser une place',
          onTap: () {
            Navigator.pop(sheet);
            unawaited(_authorizeSheet(context, group));
          },
        ),
        if (workspace.temporary) const Text('Temporary browser session'),
        KitTextControl(
          'Inviter des amis',
          onTap: () {
            Navigator.pop(sheet);
            unawaited(_inviteSheet(context, data, _expensesPocket!));
          },
        ),
        if (_timeTravel(data) case final card?) ...[
          KitTextControl(
            'Et si gardé en ₿ ›',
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
          'Relais',
          onTap: () {
            Navigator.pop(sheet);
            unawaited(_relaySheet(context, group, relayUrls));
          },
        ),
        KitTextControl(
          'Synchroniser',
          onTap: () {
            Navigator.pop(sheet);
            unawaited(
              _act(() async {
                final result = await workspace.synchronize(group);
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
            unawaited(
              _act(() async {
                final backup = await _settings.export(group);
                if (await io.saveBackup(backup.bytes, origin)) {
                  await _settings.markSaved(group, backup.frontier);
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
      if (parts.length != 2) {
        throw const FormatException('Expected member and key');
      }
      await workspace.authorizeMember(group, MemberId(parts[0]), parts[1]);
    }, done: 'Place autorisée.');
  }

  Future<void> _relaySheet(
    BuildContext context,
    GroupId group,
    List<Uri> relays,
  ) async {
    final value = await _sheet<String>(
      context,
      (sheet) => _RelayForm(initial: relays),
    );
    if (value == null) return;
    await _act(
      () => workspace.configureRelays(group, [
        for (final part in value.split(RegExp(r'[\s,]+')))
          if (part.isNotEmpty) Uri.parse(part),
      ]),
      done: 'Relais enregistrés.',
    );
  }
}

class _RelayForm extends StatefulWidget {
  const _RelayForm({required this.initial});
  final List<Uri> initial;

  @override
  State<_RelayForm> createState() => _RelayFormState();
}

class _RelayFormState extends State<_RelayForm> {
  late final _controller = TextEditingController(
    text: widget.initial.join(', '),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        KitSheetHeader(
          title: 'Relais Nostr',
          onDismiss: () => Navigator.pop(context),
          onBack: () => Navigator.pop(context),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: KitTextInput(
            controller: _controller,
            label: 'Adresses wss:// séparées par des virgules',
          ),
        ),
        KitTextControl(
          'Enregistrer les relais',
          primary: true,
          onTap: () => Navigator.pop(context, _controller.text.trim()),
        ),
      ],
    ),
  );
}
