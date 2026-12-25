part of 'group_screen.dart';

extension _Onboarding on _GroupScreenState {
  Widget _welcome(BuildContext context) {
    final type = KitTheme.typeOf(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(24),
          children: [
            Text('Bagatelle', style: type.style(44, weight: 800)),
            const Text('Partagez les dépenses d’un séjour, sans compte.'),
            const SizedBox(height: 20),
            for (final group in _groups)
              KitTextControl(
                group.localTitle,
                onTap: () => unawaited(_select(group.groupId)),
              ),
            if (!widget.readOnly) ...[
              KitTextControl(
                '+ Créer un groupe',
                primary: true,
                onTap: () => unawaited(_createGroup(context)),
              ),
              KitTextControl(
                'Rejoindre avec une invitation',
                onTap: () => unawaited(_joinGroup(context)),
              ),
            ],
            if (widget.onPrototype case final open?)
              KitTextControl('Découvrir le séjour Lisbonne', onTap: open),
          ],
        ),
      ),
    );
  }

  Future<void> _switcher(BuildContext context) async {
    final action = await _listSheet<Object>(
      context,
      'Mes groupes',
      (sheet) => [
        for (final group in _groups)
          KitTextControl(
            group.localTitle,
            onTap: () => Navigator.pop(sheet, group.groupId),
          ),
        if (!widget.readOnly) ...[
          KitTextControl(
            '+ Créer un groupe',
            onTap: () => Navigator.pop(sheet, 'create'),
          ),
          KitTextControl(
            'Rejoindre avec une invitation',
            onTap: () => Navigator.pop(sheet, 'join'),
          ),
        ],
        if (!widget.readOnly && _data != null)
          KitTextControl(
            'Inviter des amis',
            onTap: () => Navigator.pop(sheet, 'invite'),
          ),
        if (widget.onPrototype != null)
          KitTextControl(
            'Découvrir le séjour Lisbonne',
            onTap: () => Navigator.pop(sheet, 'demo'),
          ),
        if (widget.onExitPrototype != null)
          KitTextControl(
            '← Quitter la démo',
            onTap: () => Navigator.pop(sheet, 'exit-demo'),
          ),
      ],
    );
    if (!context.mounted) return;
    switch (action) {
      case final GroupId id:
        await _select(id);
      case 'create':
        await _createGroup(context);
      case 'join':
        await _joinGroup(context);
      case 'invite':
        if (_data case final data?) {
          await _inviteSheet(context, data, _expensesPocket!);
        }
      case 'demo':
        widget.onPrototype?.call();
      case 'exit-demo':
        widget.onExitPrototype?.call();
    }
  }

  Future<void> _createGroup(BuildContext context) async {
    final group = await _sheet<GroupId>(
      context,
      (sheet) => _CreateGroupForm(
        workspace: workspace,
        dismiss: () => Navigator.pop(sheet),
        created: (id) => Navigator.pop(sheet, id),
      ),
    );
    if (group != null) await _select(group);
  }

  Future<void> _joinGroup(BuildContext context) async {
    var fragment = await _textSheet(
      context,
      'Rejoindre sans compte',
      'Lien ou fragment d’invitation',
      'Rejoindre',
      emptyError: "Colle un lien d'invitation #bagatelle=… avant de continuer.",
    );
    if (fragment == null || !mounted) return;
    try {
      final joining = workspace.join(fragment);
      fragment = null;
      final id = await joining;
      await _select(id);
      _startSync(id);
      if (!context.mounted) return;
      if (_data case final data? when data.me == null) {
        await _claimSheet(context, data, alreadySynchronized: true);
      }
    } on Object {
      _feedback('Invitation invalide ou incompatible avec cet espace.');
    }
  }

  Future<void> _claimSheet(
    BuildContext context,
    _GroupData data, {
    bool alreadySynchronized = false,
  }) async {
    final group = data.local.groupId;
    final selected = await _listSheet<Object>(
      context,
      'Choisir ma place',
      (sheet) => [
        _SheetLoad<List<MemberId>?>(
          loading: 'Synchronisation en cours…',
          error: 'Impossible de lire les places. Ferme puis réessaie.',
          load: () async {
            if (!alreadySynchronized) {
              await workspace.synchronizeForClaim(group);
            }
            final projection = await workspace.ledger.project(group);
            if (await workspace.boundMember(group, projection) != null) {
              if (mounted && _group == group) await _refresh();
              return null;
            }
            final pending = await workspace.pendingMember(group);
            final pendingKey = pending == null
                ? null
                : await workspace.memberPublicKey(group, pending);
            return [
              for (final member in projection.members.values)
                if ((member.authorXOnlyPubkeyHex == null &&
                        member.claimXOnlyPubkeyHex == null) ||
                    (member.id == pending &&
                        member.authorXOnlyPubkeyHex == pendingKey))
                  member.id,
            ];
          },
          ready: (members) => members == null
              ? const Text('Ta place est déjà confirmée.')
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Choisis ta place dans le groupe. Aucun compte nécessaire.',
                    ),
                    for (final member in members)
                      KitTextControl(
                        _name(member),
                        onTap: () => Navigator.pop(sheet, member),
                      ),
                    if (members.isEmpty)
                      const Text(
                        'Aucune place libre. Demande au créateur du groupe.',
                      ),
                    KitTextControl(
                      'Demander une nouvelle place',
                      onTap: () => Navigator.pop(sheet, 'new'),
                    ),
                  ],
                ),
        ),
      ],
    );
    if (!mounted || _group != group) return;
    if (selected case final MemberId member) {
      await _act(() => workspace.claim(group, member));
    } else if (selected == 'new') {
      await _act(
        () async {
          final latest = await workspace.ledger.project(group);
          final highest = latest.members.keys.fold(
            BigInt.zero,
            (max, member) => member.index > max ? member.index : max,
          );
          final request = await workspace.requestNewSlot(
            group,
            MemberId('m${highest + BigInt.one}'),
          );
          await io.copy(request);
        },
        done: 'Demande copiée. Envoie-la au créateur pour autoriser ta nouvelle place.',
      );
    }
  }

  Future<String?> _textSheet(
    BuildContext context,
    String heading,
    String label,
    String action, {
    String? emptyError,
  }) => _sheet<String>(
    context,
    (sheet) => _TextForm(
      heading: heading,
      label: label,
      action: action,
      emptyError: emptyError,
      paste: () => _pasteOrPrompt(sheet, label),
    ),
  );
}

class _TextForm extends StatefulWidget {
  const _TextForm({
    required this.heading,
    required this.label,
    required this.action,
    this.paste,
    this.emptyError,
    this.autofocus = false,
  });
  final String heading;
  final String label;
  final String action;
  final Future<String?> Function()? paste;
  final String? emptyError;
  final bool autofocus;

  @override
  State<_TextForm> createState() => _TextFormState();
}

class _TextFormState extends State<_TextForm> {
  final _text = TextEditingController();
  String? _error;

  void _clearError() {
    if (_error != null) setState(() => _error = null);
  }

  @override
  void dispose() {
    _text.dispose();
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
            title: widget.heading,
            onDismiss: () => Navigator.pop(context),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                KitTextInput(
                  controller: _text,
                  label: widget.label,
                  autofocus: widget.autofocus,
                  onChanged: (_) => _clearError(),
                ),
                if (widget.paste case final paste?)
                  KitTextControl(
                    'Coller',
                    onTap: () async {
                      final text = await paste();
                      if (mounted && text != null) {
                        _text.text = text;
                        _clearError();
                      }
                    },
                  ),
                if (_error case final error?)
                  Semantics(liveRegion: true, child: Text(error)),
                KitTextControl(
                  widget.action,
                  primary: true,
                  onTap: () {
                    final text = _text.text.trim();
                    if (text.isEmpty) {
                      setState(
                        () =>
                            _error = widget.emptyError ?? 'Saisis une valeur.',
                      );
                      return;
                    }
                    Navigator.pop(context, text);
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _CreateGroupForm extends StatefulWidget {
  const _CreateGroupForm({
    required this.workspace,
    required this.dismiss,
    required this.created,
  });
  final GroupWorkspace workspace;
  final VoidCallback dismiss;
  final ValueChanged<GroupId> created;

  @override
  State<_CreateGroupForm> createState() => _CreateGroupFormState();
}

class _CreateGroupFormState extends State<_CreateGroupForm> {
  final _title = TextEditingController();
  final _members = [TextEditingController(), TextEditingController()];
  final _weights = [1, 1];
  Currency _currency = Currency.eur;
  AccountingPolicy _policy = AccountingPolicy.twoPocketFiatPreserved;
  int _step = 0;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    for (final member in _members) {
      member.dispose();
    }
    super.dispose();
  }

  Future<void> _next() async {
    if (_saving) return;
    if (_step == 0 && _title.text.trim().isEmpty) {
      setState(() => _error = 'Donne un nom au groupe.');
      return;
    }
    if (_step == 1 && _members.first.text.trim().isEmpty) {
      setState(() => _error = 'Indique au moins ton prénom.');
      return;
    }
    if (_step < 2) {
      setState(() {
        _step++;
        _error = null;
      });
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    FocusScope.of(context).unfocus();
    try {
      await WidgetsBinding.instance.endOfFrame;
      await Future<void>.delayed(const Duration(milliseconds: 16));
      if (!mounted) return;
      final group = await widget.workspace.create(
        title: _title.text,
        members: [
          for (final (i, member) in _members.indexed)
            if (member.text.trim().isNotEmpty)
              (name: member.text, weight: _weights[i]),
        ],
        currency: _currency,
        policy: _policy,
        yieldToUi: () => Future<void>.delayed(const Duration(milliseconds: 16)),
      );
      if (mounted) widget.created(group);
    } on Object {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Impossible de créer le groupe. Vérifie les champs.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<GroupId>(
    canPop: _step == 0 && !_saving,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && !_saving && _step > 0) {
        setState(() {
          _step--;
          _error = null;
        });
      }
    },
    child: _buildForm(context),
  );

  Widget _buildForm(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.69,
      child: Column(
        children: [
          KitSheetHeader(
            title: 'Nouveau groupe · ${_step + 1}/3',
            onDismiss: widget.dismiss,
            onBack: _step == 0
                ? null
                : () => setState(() {
                    _step--;
                    _error = null;
                  }),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_step == 0) ...[
                  KitTextInput(controller: _title, label: 'Nom du groupe'),
                  const Text('Devise du groupe'),
                  Wrap(
                    children: [
                      for (final currency in [
                        Currency.eur,
                        Currency.usd,
                        Currency.cad,
                        Currency.chf,
                        Currency.crc,
                        Currency.gbp,
                      ])
                        KitTextControl(
                          currency.code,
                          selected: _currency == currency,
                          onTap: () => setState(() => _currency = currency),
                        ),
                    ],
                  ),
                ],
                if (_step == 1) ...[
                  for (final (i, member) in _members.indexed)
                    Row(
                      children: [
                        Expanded(
                          child: KitTextInput(
                            controller: member,
                            label: i == 0 ? 'Ton prénom' : 'Prénom ${i + 1}',
                          ),
                        ),
                        KitTextControl(
                          '${_weights[i]}×',
                          onTap: () =>
                              setState(() => _weights[i] = 3 - _weights[i]),
                        ),
                      ],
                    ),
                  if (_members.length < 16)
                    KitTextControl(
                      '+ Ajouter une personne',
                      onTap: () => setState(() {
                        _members.add(TextEditingController());
                        _weights.add(1);
                      }),
                    ),
                ],
                if (_step == 2) ...[
                  const Text(
                    'La règle de calcul ne peut plus être changée ensuite.',
                  ),
                  KitTextControl(
                    'Deux poches · Fiat préservé',
                    selected:
                        _policy == AccountingPolicy.twoPocketFiatPreserved,
                    onTap: () => setState(
                      () => _policy = AccountingPolicy.twoPocketFiatPreserved,
                    ),
                  ),
                  KitTextControl(
                    'Étalon sats · Cours figé à T0',
                    selected: _policy == AccountingPolicy.satsStandardAtT0,
                    onTap: () => setState(
                      () => _policy = AccountingPolicy.satsStandardAtT0,
                    ),
                  ),
                ],
                if (_error case final text?)
                  Semantics(liveRegion: true, child: Text(text)),
              ],
            ),
          ),
          if (_saving)
            Semantics(liveRegion: true, child: const Text('Création…')),
          KitTextControl(
            _step < 2 ? 'Continuer' : 'Créer le groupe',
            primary: true,
            busy: _saving,
            onTap: _next,
          ),
        ],
      ),
    ),
  );
}
