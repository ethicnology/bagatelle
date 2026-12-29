part of 'group_screen.dart';

extension _TricountFlow on _GroupScreenState {
  Widget _tricountEntry(BuildContext context, {VoidCallback? open}) {
    final t = _l10n(context);
    if (kIsWeb) {
      return Text(t.tricountWeb, style: KitTheme.typeOf(context).caption);
    }
    if (workspace.temporary && widget.fetchTricount == null) {
      return Text(
        t.tricountPersistent,
        style: KitTheme.typeOf(context).caption,
      );
    }
    return KitTextControl(
      t.tricountImport,
      onTap: open ?? () => unawaited(_openTricount(context)),
    );
  }

  Future<void> _openTricount(BuildContext context) async {
    if (kIsWeb ||
        widget.readOnly ||
        workspace.demo ||
        (workspace.temporary && widget.fetchTricount == null)) {
      return;
    }
    final result = await _protectedInviteSheet<(GroupId, bool)>(
      context,
      (_) => _TricountSheet(workspace: workspace, fetch: widget.fetchTricount),
      dismissible: false,
    );
    if (!context.mounted || result == null || !await _select(result.$1)) return;
    if (context.mounted && result.$2) {
      if (_data case final data?) {
        await _inviteSheet(context, data, _expensesPocket!);
      }
    }
  }
}

enum _ImportStep {
  link,
  fetching,
  fetchError,
  preview,
  identity,
  creating,
  failed,
  done,
}

final class _TricountSheet extends StatefulWidget {
  const _TricountSheet({required this.workspace, required this.fetch});
  final GroupWorkspace workspace;
  final Future<TricountPreview> Function(
    TricountShareLink,
    TricountCancellation,
  )?
  fetch;

  @override
  State<_TricountSheet> createState() => _TricountSheetState();
}

final class _TricountSheetState extends State<_TricountSheet> {
  final _link = TextEditingController();
  final _scroll = ScrollController(keepScrollOffset: false);
  TricountClient? _client;
  TricountCancellation? _fetchCancellation;
  TricountImportCancellation? _createCancellation;
  TricountShareLink? _capability;
  TricountPreview? _preview;
  TricountFailure? _fetchFailure;
  TricountImportFailure? _createFailure;
  String? _member;
  GroupId? _group;
  int _adjusted = 0;
  bool _committing = false;
  _ImportStep _step = _ImportStep.link;

  void _show(_ImportStep step) {
    if (!mounted) return;
    setState(() => _step = step);
  }

  void _validate(String text) {
    try {
      setState(() => _capability = TricountShareLink.parse(text));
    } on TricountException {
      setState(() => _capability = null);
    }
  }

  void _close({bool invite = false}) {
    if (_committing) return;
    final group = _group;
    _fetchCancellation?.cancel();
    _createCancellation?.cancel();
    Navigator.pop(context, group == null ? null : (group, invite));
  }

  Future<void> _read() async {
    final capability = _capability;
    if (kIsWeb || capability == null || _step == _ImportStep.fetching) return;
    FocusScope.of(context).unfocus();
    final cancel = _fetchCancellation = TricountCancellation();
    _show(_ImportStep.fetching);
    try {
      final preview = await (widget.fetch ?? _readSource)(capability, cancel);
      if (!mounted || !identical(cancel, _fetchCancellation)) return;
      _link.clear();
      _capability = null;
      _preview = preview;
      _show(_ImportStep.preview);
    } on TricountException catch (error) {
      if (!mounted || !identical(cancel, _fetchCancellation)) return;
      _fetchFailure = error.failure;
      _show(_ImportStep.fetchError);
    } on Object {
      if (!mounted || !identical(cancel, _fetchCancellation)) return;
      _fetchFailure = TricountFailure.unreadableFormat;
      _show(_ImportStep.fetchError);
    }
  }

  Future<TricountPreview> _readSource(
    TricountShareLink link,
    TricountCancellation cancel,
  ) => (_client ??= TricountClient()).fetch(link, cancellation: cancel);

  Future<void> _create() async {
    final member = _member;
    if (member == null || _step == _ImportStep.creating) return;
    final cancellation = _createCancellation = TricountImportCancellation();
    _show(_ImportStep.creating);
    try {
      final result = await widget.workspace.importTricount(
        _preview!,
        member,
        cancellation: cancellation,
        onCommit: () {
          if (!mounted) {
            cancellation.cancel();
            cancellation.check();
          }
          setState(() => _committing = true);
        },
      );
      if (!mounted) return;
      _committing = false;
      _group = result.group;
      _adjusted = result.adjustedLabels;
      _show(_ImportStep.done);
    } on TricountImportException catch (error) {
      if (!mounted) return;
      _committing = false;
      _createFailure = error.reason;
      _show(_ImportStep.failed);
    }
  }

  @override
  void dispose() {
    _fetchCancellation?.cancel();
    _createCancellation?.cancel();
    _client?.close();
    _link.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = _l10n(context);
    final data = _preview;
    final top = switch (_step) {
      _ImportStep.link => [
        KitTextInput(
          controller: _link,
          label: t.tricountLink,
          privateEntry: true,
          keyboardType: TextInputType.url,
          onChanged: _validate,
        ),
        if (_link.text.isNotEmpty && _capability == null)
          Text(t.tricountInvalid),
        _heading(context, t.tricountPrivacy),
        Text(t.tricountPrivacyBody),
        Text(t.tricountCopyOnly),
        KitTextControl(
          t.tricountRead,
          primary: true,
          onTap: _capability == null ? null : () => unawaited(_read()),
        ),
      ],
      _ImportStep.fetching => _status(context, t.tricountFetching),
      _ImportStep.fetchError => [
        _heading(context, switch (_fetchFailure) {
          TricountFailure.offline => t.tricountOffline,
          TricountFailure.timeout => t.tricountTimeout,
          TricountFailure.refused ||
          TricountFailure.redirectRefused ||
          TricountFailure.notFound => t.tricountRefused,
          TricountFailure.unsupportedCurrency => t.tricountCurrency,
          _ => t.tricountUnreadable,
        }),
      ],
      _ImportStep.preview => [
        _heading(context, data!.title),
        Text(t.tricountOnePerson),
        if (data.hasSkippedRows) Text(t.tricountIncomplete),
        if (data.members.length > 16) Text(t.tricountLimits),
        if (data.rows.isEmpty && !data.hasSkippedRows) Text(t.tricountEmpty),
      ],
      _ImportStep.identity => [
        _heading(context, t.whoAreYou),
        Text(data!.title),
        for (final member in data.members.values)
          KitRadioChoice(
            member.name,
            checked: _member == member.id,
            onTap: () => setState(() => _member = member.id),
          ),
      ],
      _ImportStep.creating => [
        ..._status(context, t.tricountCreating),
        Text(_committing ? t.tricountCommitting : t.tricountCanCancel),
      ],
      _ImportStep.failed => [
        _heading(context, switch (_createFailure) {
          TricountImportFailure.unknown => t.tricountUnknown,
          TricountImportFailure.limits => t.tricountLimits,
          _ => t.tricountFailed,
        }),
      ],
      _ImportStep.done => [
        const Align(alignment: Alignment.centerLeft, child: KitCheckIcon()),
        _heading(context, t.tricountDone),
        Text(data!.title),
        Text(t.tricountAuthored),
        Text(t.tricountOriginal),
        if (data.hasSkippedRows)
          Text(t.tricountSkipped('${data.skipped.length}')),
        if (_adjusted > 0 ||
            data.titleAdjusted ||
            data.members.values.any((member) => member.nameAdjusted))
          Text(t.tricountLabels),
      ],
    };
    final skipped = _step == _ImportStep.preview
        ? data!.skipped
        : const <TricountSkippedRow>[];
    final bottom = _step != _ImportStep.preview
        ? const <Widget>[]
        : [
            for (final member in data!.members.values)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(member.name),
                  KitFormattedAmount(
                    amount: kitAmount(
                      data.balances[member.id]!,
                      Pocket.fiat(data.currency),
                      signed: true,
                    ),
                  ),
                ],
              ),
          ];
    final controls = switch (_step) {
      _ImportStep.link => const <Widget>[],
      _ImportStep.fetching || _ImportStep.creating => [
        KitTextControl(t.tricountCancel, onTap: _committing ? null : _close),
      ],
      _ImportStep.fetchError => [
        KitTextControl(
          t.tricountChangeLink,
          onTap: () => _show(_ImportStep.link),
        ),
        if (_fetchFailure == TricountFailure.timeout ||
            _fetchFailure == TricountFailure.offline)
          KitTextControl(
            t.tricountRetry,
            primary: true,
            onTap: () => unawaited(_read()),
          ),
      ],
      _ImportStep.preview => [
        KitTextControl(
          t.tricountChoose,
          primary: true,
          onTap: data!.members.length > 16
              ? null
              : () => _show(_ImportStep.identity),
        ),
      ],
      _ImportStep.identity => [
        KitTextControl(
          t.tricountCreate,
          primary: true,
          onTap: _member == null ? null : () => unawaited(_create()),
        ),
      ],
      _ImportStep.failed => [
        if (_createFailure != TricountImportFailure.unknown)
          KitTextControl(
            t.tricountRetry,
            onTap: () => _show(_ImportStep.identity),
          ),
        KitTextControl(t.tricountClose, onTap: _close),
      ],
      _ImportStep.done => [
        KitTextControl(t.tricountOpen, onTap: _close),
        if (data!.members.length > 1)
          KitTextControl(
            t.inviteFriends,
            primary: true,
            onTap: () => _close(invite: true),
          ),
      ],
    };
    final height = MediaQuery.sizeOf(context).height;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return PopScope(
      canPop: !_committing && _step != _ImportStep.done,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _step == _ImportStep.done) _close();
      },
      child: Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: SizedBox(
          height: (height * .9 - keyboard).clamp(160, height).toDouble(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_committing)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(t.tricountImport),
                )
              else
                KitSheetHeader(
                  title: _step == _ImportStep.preview
                      ? t.tricountPreview
                      : t.tricountImport,
                  onBack: _step == _ImportStep.identity
                      ? () => _show(_ImportStep.preview)
                      : null,
                  onDismiss: _close,
                ),
              Expanded(
                child: ListView.builder(
                  key: ValueKey(_step),
                  controller: _scroll,
                  padding: const EdgeInsets.all(16),
                  itemCount: top.length + skipped.length + bottom.length,
                  itemBuilder: (context, index) {
                    final body = index < top.length
                        ? top[index]
                        : index < top.length + skipped.length
                        ? _skipped(context, skipped[index - top.length])
                        : bottom[index - top.length - skipped.length];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: body,
                    );
                  },
                ),
              ),
              if (controls.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: controls,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _heading(BuildContext context, String label) =>
      Text(label, style: KitTheme.typeOf(context).style(24, weight: 800));

  List<Widget> _status(BuildContext context, String title) => [
    Semantics(liveRegion: true, child: _heading(context, title)),
    Align(
      alignment: Alignment.centerLeft,
      child: KitActivity(color: KitTheme.colorsOf(context).ink),
    ),
  ];

  Widget _skipped(BuildContext context, TricountSkippedRow row) {
    final t = _l10n(context);
    final day = row.date?.calendarDay;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (row.title case final title?) Text(title),
        Text(
          [
            if (day != null)
              KitTheme.stringsOf(context)
                  .formatCalendarDayLabel(day.day, day.month, day.year),
            if (row.currency case final currency?) currency.code,
            switch (row.reason) {
              TricountSkipReason.unconfirmedFormat => t.tricountUnconfirmed,
              TricountSkipReason.inactive => t.tricountInactive,
              _ => t.tricountUnreadableRow,
            },
          ].join(' · '),
          style: KitTheme.typeOf(context).caption,
        ),
      ],
    );
  }
}
