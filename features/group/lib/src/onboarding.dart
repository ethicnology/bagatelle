part of 'group_screen.dart';

extension _Onboarding on _GroupScreenState {
  Widget _welcome(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final t = _l10n(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(24),
          children: [
            Text(t.appTitle, style: type.style(44, weight: 800)),
            Text(t.welcomeTagline),
            const SizedBox(height: 20),
            for (final group in _groups)
              _groupSummaryRow(
                context,
                group,
                _groupSummary(group.groupId),
                () => unawaited(_select(group.groupId)),
              ),
            if (!widget.readOnly) ...[
              KitTextControl(
                t.createGroupButton,
                primary: true,
                onTap: () => unawaited(_createGroup(context)),
              ),
              KitTextControl(
                t.joinWithInvitation,
                onTap: () => unawaited(_joinGroup(context)),
              ),
              if (!workspace.demo) _tricountEntry(context),
            ],
            if (widget.onPrototype case final open?)
              KitTextControl(t.discoverLisbonDemo, onTap: open),
          ],
        ),
      ),
    );
  }

  Future<void> _switcher(BuildContext context) async {
    final t = _l10n(context);
    final summaries = {
      for (final group in _groups) group: _groupSummary(group.groupId),
    };
    final action = await _sheet<Object>(context, (sheet) {
      final size = MediaQuery.sizeOf(sheet);
      return SizedBox(
        height: size.height * (size.width < 600 ? .90 : .72),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            KitSheetHeader(
              title: t.allMyGroups,
              onBack: () => Navigator.pop(sheet),
              onDismiss: () => Navigator.pop(sheet),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  for (final MapEntry(key: group, value: summary)
                      in summaries.entries)
                    _groupSummaryRow(
                      sheet,
                      group,
                      summary,
                      () => Navigator.pop(sheet, group.groupId),
                    ),
                  if (!widget.readOnly && _data != null)
                    KitTextControl(
                      t.inviteFriends,
                      onTap: () => Navigator.pop(sheet, 'invite'),
                    ),
                  if (widget.onPrototype != null)
                    KitTextControl(
                      t.discoverLisbonDemo,
                      onTap: () => Navigator.pop(sheet, 'demo'),
                    ),
                  if (widget.onExitPrototype != null)
                    KitTextControl(
                      t.exitDemo,
                      onTap: () => Navigator.pop(sheet, 'exit-demo'),
                    ),
                ],
              ),
            ),
            if (!widget.readOnly)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!workspace.demo)
                      _tricountEntry(
                        sheet,
                        open: () => Navigator.pop(sheet, 'tricount'),
                      ),
                    KitTextControl(
                      t.joinGroupTitle,
                      secondary: true,
                      onTap: () => Navigator.pop(sheet, 'join'),
                    ),
                    const SizedBox(height: 8),
                    KitTextControl(
                      t.newGroupTitle,
                      primary: true,
                      onTap: () => Navigator.pop(sheet, 'create'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    });
    if (!context.mounted) return;
    switch (action) {
      case 'tricount':
        await _openTricount(context);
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

  Future<(GroupProjection, KitAmount?)?> _groupSummary(GroupId group) async {
    try {
      return await _readGroupSummary(group);
    } on Object {
      return null;
    }
  }

  Future<(GroupProjection, KitAmount?)> _readGroupSummary(GroupId group) async {
    final projection = await workspace.project(group);
    final actor = await workspace.boundMember(group, projection);
    if (actor == null) return (projection, null);
    final preferred =
        await workspace.startsInSats(group) ||
        (projection.genesis?.payload as GroupCreated?)?.accountingPolicy ==
            AccountingPolicy.satsStandardAtT0;
    final fiat =
        (projection.genesis?.payload as GroupCreated?)?.defaultFiatCurrency;
    final pockets = [
      if (preferred) Pocket.sats,
      if (fiat != null) Pocket.fiat(fiat),
      if (!preferred) Pocket.sats,
    ];
    for (final pocket in pockets) {
      final amount = projection.netBalancesByPocket[pocket]?[actor];
      if (amount != null && amount != BigInt.zero) {
        return (projection, kitAmount(amount, pocket, signed: true));
      }
    }
    return (projection, null);
  }

  Widget _groupSummaryRow(
    BuildContext context,
    LocalLedgerGroup group,
    Future<(GroupProjection, KitAmount?)?> summary,
    VoidCallback onTap,
  ) => StreamBuilder<GroupId>(
    stream: workspace.changes.where((id) => id == group.groupId),
    builder: (context, _) => FutureBuilder(
      future: summary,
      builder: (context, snapshot) {
        final t = _l10n(context);
        final selected = group.groupId == _group;
        final unavailable =
            (selected && !_loading && _data == null) ||
            (snapshot.connectionState == ConnectionState.done &&
                snapshot.data == null);
        final projection = unavailable ? null : snapshot.data?.$1;
        final amount = unavailable ? null : snapshot.data?.$2;
        final balanced =
            projection != null &&
            projection.expenses.isNotEmpty &&
            projection.provisionalExpenses.isEmpty &&
            projection.pendingMissingParentOpIds.isEmpty &&
            projection.netBalancesByPocket.values.every(
              (balances) =>
                  balances.values.every((amount) => amount == BigInt.zero),
            );
        final type = KitTheme.typeOf(context);
        return KitSummaryRow(
          title: group.localTitle,
          subtitle: unavailable || workspace.groupDegraded(group.groupId)
              ? t.degradedGroup
              : projection == null
              ? null
              : t.groupParticipantCount(projection.members.length),
          value: amount != null
              ? KitFormattedAmount(amount: amount, keepWhole: true)
              : balanced
              ? Text(t.atBalance, style: type.caption)
              : null,
          spokenValue:
              amount?.spokenIn(context) ?? (balanced ? t.atBalance : null),
          selected: selected,
          onTap: onTap,
        );
      },
    ),
  );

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
    final t = _l10n(context);
    final fragment = await _textSheet(
      context,
      t.joinWithoutAccount,
      t.invitationInputLabel,
      t.joinAction,
      emptyError: t.invitationEmptyError,
      privateEntry: true,
    );
    if (fragment == null || !context.mounted) return;
    await _openInvite(context, fragment);
  }

  Future<void> _openInvite(BuildContext context, String fragment) async {
    if (!mounted) return;
    if (_openingInvite || _incomingInviteBlocked) {
      _retainInvite(fragment);
      return;
    }
    _change(() => _openingInvite = true);
    try {
      final id = await workspace.join(fragment);
      if (!mounted) return;
      if (_incomingInviteBlocked || !await _select(id)) {
        if (mounted && _waitingInvite == null) _retainInvite(fragment);
        return;
      }
      if (!mounted) return;
      if (_data case final data? when data.me == null) {
        await _claimSheet(this.context, data);
      }
    } on Object {
      if (mounted) _feedback(_t.invalidInvitation);
    } finally {
      if (mounted) _change(() => _openingInvite = false);
      _openWaitingInvite();
    }
  }

  Future<void> _claimSheet(
    BuildContext context,
    _GroupData data, {
    bool addExpenseAfter = false,
  }) async {
    if (_claimOpen) return;
    _claimOpen = true;
    try {
      await _chooseIdentity(context, data, addExpenseAfter);
    } finally {
      _claimOpen = false;
      _openWaitingInvite();
    }
  }

  Future<void> _chooseIdentity(
    BuildContext context,
    _GroupData data,
    bool addExpenseAfter,
  ) async {
    final t = _l10n(context);
    final group = data.local.groupId;
    final pending = await workspace.pendingNamedSlot(group);
    if (!mounted || !context.mounted || _group != group) return;
    if (pending != null &&
        !(await workspace.project(group)).members.containsKey(pending.member)) {
      if (!context.mounted || _group != group) return;
      await _namedSlotSheet(
        context,
        data,
        pending.name,
        pending.text,
        restored: pending.unconfirmed,
        addExpenseAfter: addExpenseAfter,
      );
      return;
    }
    if (!context.mounted || _group != group) return;
    final selected = await _listSheet<Object>(
      context,
      t.whoAreYou,
      (sheet) => [
        StreamBuilder<GroupId>(
          stream: workspace.changes.where((id) => id == group),
          builder: (_, snapshot) {
            if (!snapshot.hasData) return _identityChoices(sheet, data);
            return FutureBuilder(
              future: _availableIdentities(group),
              builder: (_, available) => _identityButtons(
                sheet,
                available.data ?? _openIdentities(data),
              ),
            );
          },
        ),
      ],
    );
    if (!mounted || !context.mounted || _group != group) return;
    if (selected case final MemberId member) {
      await _claimChosenIdentity(context, group, member, addExpenseAfter);
    } else if (selected == 'new') {
      if (!context.mounted) return;
      final lt = _l10n(context);
      final name = await _textSheet(
        context,
        lt.addMyNameTitle,
        lt.yourFirstName,
        lt.continueAction,
      );
      if (name == null) return;
      await _act(() async {
        final request = await workspace.requestNamedSlot(group, name);
        if (context.mounted && _group == group) {
          await _namedSlotSheet(
            context,
            data,
            name.trim(),
            request,
            addExpenseAfter: addExpenseAfter,
          );
        }
      });
    }
  }

  Future<void> _claimChosenIdentity(
    BuildContext context,
    GroupId group,
    MemberId member,
    bool addExpenseAfter,
  ) async {
    if (!context.mounted || _group != group) return;
    try {
      await workspace.claim(group, member);
      await _refresh();
      final openAfter = addExpenseAfter;
      if (openAfter && context.mounted) {
        if (_data case final latest? when latest.me != null) {
          await _expenseSheet(context, latest);
        }
      } else if (context.mounted) {
        final lt = _l10n(context);
        _feedback(
          lt.identityConfirmed,
          actionLabel: lt.addExpenseButton,
          onAction: () {
            _feedback(null);
            if (context.mounted) {
              if (_data case final latest? when latest.me != null) {
                unawaited(_expenseSheet(context, latest));
              }
            }
          },
        );
      }
    } on Object {
      _feedback(_t.seatUnavailable);
    }
  }

  Future<void> _namedSlotSheet(
    BuildContext context,
    _GroupData data,
    String name,
    String request, {
    bool restored = false,
    required bool addExpenseAfter,
  }) async {
    var waiting = restored;
    var sharing = false;
    String? feedback;
    final group = data.local.groupId;
    final changes = workspace.changes.where((id) => id == group);
    Future<MemberId?> authorizedMember() async {
      final pending = await workspace.pendingNamedSlot(group);
      if (pending == null || pending.text != request) return null;
      final projection = await workspace.project(group);
      final binding = projection.members[pending.member]?.authorXOnlyPubkeyHex;
      if (binding == null ||
          binding != await workspace.memberPublicKey(group, pending.member)) {
        return null;
      }
      return pending.member;
    }

    final selected = await _protectedInviteSheet<MemberId>(
      context,
      (sheet) => StatefulBuilder(
        builder: (sheet, update) {
          final t = _l10n(sheet);
          final type = KitTheme.typeOf(sheet);
          void close() => Navigator.pop(sheet);
          Future<void> send(BuildContext button) async {
            if (sharing) return;
            final origin = _shareOrigin(button);
            update(() => sharing = true);
            try {
              await workspace.setNamedSlotHandoff(
                group,
                request,
                unconfirmed: true,
              );
              if (!sheet.mounted) return;
              final result = await io.shareJoinRequest(request, origin);
              if (result == JoinRequestShareOutcome.dismissed) {
                await workspace.setNamedSlotHandoff(
                  group,
                  request,
                  unconfirmed: waiting,
                );
              } else if (sheet.mounted) {
                update(() => waiting = true);
              }
            } on Object {
              if (sheet.mounted) update(() => feedback = t.actionFailed);
            } finally {
              if (sheet.mounted) update(() => sharing = false);
            }
          }

          return StreamBuilder<GroupId>(
            stream: changes,
            builder: (sheet, _) => FutureBuilder<MemberId?>(
              future: authorizedMember(),
              builder: (_, authorization) {
                final authorized = authorization.data;
                return SizedBox(
                  height: MediaQuery.sizeOf(sheet).height * .88,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      KitSheetHeader(
                        title: authorized != null
                            ? t.joinRequestAuthorized
                            : waiting
                            ? t.joinRequestWaiting
                            : t.joinRequestReady,
                        onBack: close,
                        onDismiss: close,
                      ),
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            Text(data.local.localTitle, style: type.caption),
                            const SizedBox(height: 12),
                            Text(
                              authorized != null
                                  ? t.joinRequestAuthorized
                                  : waiting
                                  ? t.joinRequestNeedsCreator(name)
                                  : t.joinRequestPrepared(name),
                              style: type.style(20, weight: 800),
                            ),
                            const SizedBox(height: 12),
                            if (waiting && authorized == null)
                              Text(
                                t.joinRequestReceiptUnknown,
                                style: type.caption,
                              ),
                            Text(t.joinRequestReadOnly, style: type.caption),
                            if (feedback case final message?)
                              Semantics(liveRegion: true, child: Text(message)),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (authorized != null)
                              KitTextControl(
                                t.joinRequestClaim,
                                primary: true,
                                onTap: () => Navigator.pop(sheet, authorized),
                              )
                            else ...[
                              KitTextControl(
                                t.joinRequestCopy,
                                secondary: true,
                                onTap: () async {
                                  try {
                                    await io.copySensitive(request);
                                    if (sheet.mounted) {
                                      update(
                                        () => feedback = t.joinRequestCopied,
                                      );
                                    }
                                  } on Object {
                                    if (sheet.mounted) {
                                      update(() => feedback = t.actionFailed);
                                    }
                                  }
                                },
                              ),
                              const SizedBox(height: 8),
                              Builder(
                                builder: (button) => KitTextControl(
                                  waiting
                                      ? t.joinRequestResend
                                      : t.joinRequestSend,
                                  primary: true,
                                  onTap: sharing
                                      ? null
                                      : () => unawaited(send(button)),
                                ),
                              ),
                            ],
                            if (waiting || authorized != null)
                              KitTextControl(
                                KitTheme.stringsOf(sheet).close,
                                onTap: close,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          );
        },
      ),
    );
    if (selected != null &&
        await authorizedMember() == selected &&
        context.mounted) {
      await _claimChosenIdentity(context, group, selected, addExpenseAfter);
    }
  }

  Map<MemberId, String> _openIdentities(_GroupData data) => {
    for (final member in data.projection.members.values)
      if (member.authorXOnlyPubkeyHex == null &&
          member.claimXOnlyPubkeyHex == null)
        member.id: data.names[member.id] ?? member.id.value,
  };

  Future<Map<MemberId, String>> _availableIdentities(GroupId group) async {
    final projection = await workspace.project(group);
    final names = await workspace.names(group, projection: projection);
    final pending = await workspace.pendingMember(group);
    return {
      for (final member in projection.members.values)
        if ((member.authorXOnlyPubkeyHex == null &&
                member.claimXOnlyPubkeyHex == null) ||
            (member.id == pending &&
                member.authorXOnlyPubkeyHex ==
                    await workspace.memberPublicKey(group, member.id)))
          member.id: names[member.id] ?? member.id.value,
    };
  }

  Widget _identityChoices(BuildContext sheet, _GroupData data) => FutureBuilder(
    future: _availableIdentities(data.local.groupId),
    builder: (_, available) =>
        _identityButtons(sheet, available.data ?? _openIdentities(data)),
  );

  Widget _identityButtons(BuildContext sheet, Map<MemberId, String> choices) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final entry in choices.entries)
            KitTextControl(
              entry.value,
              onTap: () => Navigator.pop(sheet, entry.key),
            ),
          KitTextControl(
            _l10n(sheet).addMyNameButton,
            onTap: () => Navigator.pop(sheet, 'new'),
          ),
        ],
      );

  Future<String?> _textSheet(
    BuildContext context,
    String heading,
    String label,
    String action, {
    String? emptyError,
    bool privateEntry = false,
  }) {
    final open = privateEntry ? _protectedInviteSheet<String> : _sheet<String>;
    return open(
      context,
      (sheet) => _TextForm(
        heading: heading,
        label: label,
        action: action,
        emptyError: emptyError,
        privateEntry: privateEntry,
        paste: () => _pasteOrPrompt(sheet, label, privateEntry: privateEntry),
      ),
    );
  }
}

class _TextForm extends StatefulWidget {
  const _TextForm({
    required this.heading,
    required this.label,
    required this.action,
    this.paste,
    this.emptyError,
    this.autofocus = false,
    this.privateEntry = false,
    this.initial = '',
  });
  final String heading;
  final String label;
  final String action;
  final Future<String?> Function()? paste;
  final String? emptyError;
  final bool autofocus;
  final bool privateEntry;
  final String initial;

  @override
  State<_TextForm> createState() => _TextFormState();
}

class _TextFormState extends State<_TextForm> {
  late final _text = TextEditingController(text: widget.initial);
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
                  privateEntry: widget.privateEntry,
                  onChanged: (_) => _clearError(),
                ),
                if (widget.paste case final paste?)
                  KitTextControl(
                    _l10n(context).pasteAction,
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
                        () => _error =
                            widget.emptyError ?? _l10n(context).enterValueError,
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
  final _me = TextEditingController();
  final _member = TextEditingController();
  final _memberFocus = FocusNode();
  final _members = <String>[];
  Currency _currency = Currency.eur;
  AccountingPolicy _policy = AccountingPolicy.twoPocketFiatPreserved;
  bool _currencyOpen = false;
  bool _advanced = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _me.dispose();
    _member.dispose();
    _memberFocus.dispose();
    super.dispose();
  }

  void _addMember() {
    final name = _member.text.trim();
    if (!_saving && name.isNotEmpty && _members.length < 15) {
      setState(() => _members.add(name));
      _member.clear();
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final t = _l10n(context);
    if (_title.text.trim().isEmpty) {
      setState(() => _error = t.groupNameRequired);
      return;
    }
    if (_me.text.trim().isEmpty) {
      setState(() => _error = t.ownFirstNameRequired);
      return;
    }
    _addMember();
    setState(() {
      _saving = true;
      _error = null;
    });
    FocusScope.of(context).unfocus();
    try {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final group = await widget.workspace.create(
        title: _title.text,
        members: [
          (name: _me.text, weight: 1),
          for (final member in _members) (name: member, weight: 1),
        ],
        currency: _currency == Currency.sats ? Currency.eur : _currency,
        startInSats: _currency == Currency.sats,
        policy: _policy,
      );
      if (mounted) widget.created(group);
    } on Object {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = t.createGroupError;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) =>
      PopScope<GroupId>(canPop: !_saving, child: _buildForm(context));

  Widget _buildForm(BuildContext context) {
    final t = _l10n(context);
    final type = KitTheme.typeOf(context);
    final fiat = _currency == Currency.sats ? Currency.eur : _currency;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height:
            MediaQuery.sizeOf(context).height *
            (MediaQuery.sizeOf(context).width < 600 ? .90 : .82),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            KitSheetHeader(
              title: t.newGroupTitle,
              onBack: _saving ? null : widget.dismiss,
              onDismiss: () {
                if (!_saving) widget.dismiss();
              },
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(t.groupNameLabel, style: type.style(14, weight: 700)),
                  KitTextInput(
                    controller: _title,
                    label: t.groupNameExample,
                    outlined: true,
                  ),
                  const SizedBox(height: 12),
                  KitSummaryRow(
                    title: t.groupStartCurrency,
                    value: _currency == Currency.sats
                        ? const KitPocketLabel(KitPocket.sats)
                        : Text(_currency.code),
                    spokenValue: _currency == Currency.sats
                        ? KitPocket.sats.spokenUnit
                        : _currency.code,
                    onTap: () => setState(() => _currencyOpen = !_currencyOpen),
                  ),
                  if (_currencyOpen)
                    Wrap(
                      children: [
                        for (final currency in [
                          Currency.eur,
                          Currency.usd,
                          Currency.cad,
                          Currency.chf,
                          Currency.crc,
                          Currency.gbp,
                          Currency.sats,
                        ])
                          KitTextControl(
                            '',
                            pocket: kitPocket(
                              currency == Currency.sats
                                  ? Pocket.sats
                                  : Pocket.fiat(currency),
                            ),
                            selected: _currency == currency,
                            onTap: () => setState(() {
                              _currency = currency;
                              _currencyOpen = false;
                            }),
                          ),
                      ],
                    ),
                  const SizedBox(height: 12),
                  Text(t.yourFirstName, style: type.style(14, weight: 700)),
                  KitTextInput(
                    controller: _me,
                    label: t.yourFirstName,
                    outlined: true,
                  ),
                  if (_members.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(t.groupParticipantsSection, style: type.caption),
                    for (final (index, name) in _members.indexed)
                      Row(
                        children: [
                          KitParticipantMark(
                            id: MemberId('m${index + 1}'),
                            initials: String.fromCharCode(name.runes.first)
                                .toUpperCase(),
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: Text(name)),
                          KitTextControl(
                            '×',
                            label: t.removeParticipant(name),
                            onTap: () =>
                                setState(() => _members.removeAt(index)),
                          ),
                        ],
                      ),
                  ],
                  if (_members.length < 15) ...[
                    const SizedBox(height: 12),
                    Text(
                      t.addParticipantLabel,
                      style: type.style(14, weight: 700),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: CallbackShortcuts(
                            bindings: {
                              const SingleActivator(LogicalKeyboardKey.enter):
                                  _addMember,
                              const SingleActivator(
                                LogicalKeyboardKey.numpadEnter,
                              ): _addMember,
                            },
                            child: _memberInput(context),
                          ),
                        ),
                        KitTextControl(
                          '+',
                          label: t.addParticipantTooltip,
                          onTap: _addMember,
                        ),
                      ],
                    ),
                  ],
                  KitTextControl(
                    t.groupAdvancedOptions,
                    alignment: Alignment.centerLeft,
                    padding: EdgeInsets.zero,
                    trailingAtEnd: true,
                    toggled: _advanced,
                    trailing: KitChevronIcon(up: _advanced),
                    onTap: () => setState(() => _advanced = !_advanced),
                  ),
                  Text(t.groupAccountingSection, style: type.caption),
                  if (_advanced) ...[
                    KitRadioChoice(
                      t.groupKeepFiatAndBitcoin(fiat.code),
                      checked:
                          _policy == AccountingPolicy.twoPocketFiatPreserved,
                      onTap: () => setState(
                        () => _policy = AccountingPolicy.twoPocketFiatPreserved,
                      ),
                    ),
                    if (_policy == AccountingPolicy.twoPocketFiatPreserved)
                      Text(t.groupFiatPolicyExplanation, style: type.caption),
                    KitRadioChoice(
                      t.groupAllInBitcoin,
                      checked: _policy == AccountingPolicy.satsStandardAtT0,
                      onTap: () => setState(
                        () => _policy = AccountingPolicy.satsStandardAtT0,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (_saving)
              Semantics(liveRegion: true, child: Text(t.creatingGroup)),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: ListenableBuilder(
                listenable: Listenable.merge([_title, _me]),
                builder: (context, _) {
                  final validation = _title.text.trim().isEmpty
                      ? t.groupNameRequired
                      : _me.text.trim().isEmpty
                      ? t.ownFirstNameRequired
                      : null;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if ((_error ?? validation) case final reason?)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Semantics(
                            liveRegion: true,
                            child: Text(reason, style: type.caption),
                          ),
                        ),
                      KitTextControl(
                        t.createGroupSubmit,
                        primary: true,
                        busy: _saving,
                        onTap: validation == null ? _save : null,
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _memberInput(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final t = _l10n(context);
    return Semantics(
      label: t.addParticipantLabel,
      child: SizedBox(
        height: 48,
        child: DecoratedBox(
          key: const ValueKey('new-group-member-outline'),
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            border: Border.all(color: type.colors.hairline),
          ),
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _member,
                builder: (_, value, _) => value.text.isEmpty
                    ? IgnorePointer(
                        child: ExcludeSemantics(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Text(
                              t.groupParticipantPlaceholder,
                              style: type.caption,
                            ),
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: EditableText(
                  controller: _member,
                  focusNode: _memberFocus,
                  style: type.body,
                  cursorColor: type.colors.ink,
                  backgroundCursorColor: type.colors.secondary,
                  textInputAction: TextInputAction.done,
                  onEditingComplete: _addMember,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
