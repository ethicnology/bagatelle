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
    // Selecting the import replaces the old group's scaffold, including the
    // context supplied by its switcher. Open the invitation from our State.
    if (mounted && result.$2) {
      if (_data case final data?) {
        await _inviteSheet(this.context, data, _expensesPocket!);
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
  Map<String, String> _displayNames = const {};
  Set<String> _homonyms = const {};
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
      _displayNames = tricountDisplayNames(preview);
      final counts = <String, int>{};
      for (final member in preview.members.values) {
        counts.update(member.name, (count) => count + 1, ifAbsent: () => 1);
      }
      _homonyms = {
        for (final member in preview.members.values)
          if (counts[member.name]! > 1) member.id,
      };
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

  void _backToLink() {
    _preview = null;
    _displayNames = const {};
    _homonyms = const {};
    _member = null;
    _show(_ImportStep.link);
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
    final type = KitTheme.typeOf(context);
    final data = _preview;
    final back = switch (_step) {
      _ImportStep.preview => _backToLink,
      _ImportStep.identity => () => _show(_ImportStep.preview),
      _ImportStep.fetching || _ImportStep.creating => _close,
      _ImportStep.fetchError => _backToLink,
      _ImportStep.failed =>
        _createFailure == TricountImportFailure.unknown
            ? _close
            : () => _show(_ImportStep.identity),
      _ => null,
    };
    final backWithinPreview =
        _step == _ImportStep.preview || _step == _ImportStep.identity;
    final top = switch (_step) {
      _ImportStep.link => [
        _heading(context, t.tricountLink),
        const SizedBox(height: 8),
        KitTextInput(
          controller: _link,
          label: t.tricountLink,
          placeholder: 'https://tricount.com/…',
          outlined: true,
          privateEntry: true,
          keyboardType: TextInputType.url,
          onChanged: _validate,
          height: MediaQuery.textScalerOf(context).scale(16) > 25 ? 64 : 48,
          textStyle: type.body,
        ),
        if (_link.text.isNotEmpty && _capability == null) ...[
          const SizedBox(height: 8),
          Semantics(liveRegion: true, child: Text(t.tricountInvalid)),
        ],
        const SizedBox(height: 16),
        const _TricountRule(),
        const SizedBox(height: 16),
        _heading(context, t.tricountPrivacy),
        const SizedBox(height: 6),
        Text(t.tricountPrivacyBody),
        const SizedBox(height: 8),
        Text(t.tricountUnofficial, style: type.caption),
        const SizedBox(height: 16),
        Text(t.tricountCopyOnly, style: type.caption),
        const SizedBox(height: 16),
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
          TricountFailure.appVersionRefused => t.tricountAppVersionRefused,
          TricountFailure.refused ||
          TricountFailure.redirectRefused ||
          TricountFailure.notFound => t.tricountRefused,
          TricountFailure.unsupportedCurrency => t.tricountCurrency,
          _ => t.tricountUnreadable,
        }),
      ],
      _ImportStep.preview => [
        _heading(context, data!.title, size: 28),
        const SizedBox(height: 4),
        Text(
          t.tricountToCopy(data.members.length, data.rows.length),
          style: type.caption,
        ),
        const SizedBox(height: 16),
        Text(t.tricountOnePerson),
        if (data.rows.any((row) => row.kind == TricountRowKind.transfer))
          Text(t.tricountRepaymentsIncluded),
        if (data.members.length > 16) ...[
          const SizedBox(height: 16),
          _TricountNotice(t.tricountLimits),
        ],
        if (data.rows.isEmpty && !data.hasSkippedRows) ...[
          const SizedBox(height: 16),
          _TricountNotice(t.tricountEmpty),
        ],
        if (data.hasSkippedRows) ...[
          const SizedBox(height: 16),
          _TricountNotice(t.tricountIncomplete(data.skipped.length)),
        ],
        if (_homonyms.isNotEmpty) ...[
          const SizedBox(height: 16),
          _TricountNotice(t.tricountHomonyms),
        ],
      ],
      _ImportStep.identity => [
        _heading(context, t.whoAreYou, size: 28),
        const SizedBox(height: 4),
        Text(data!.title, style: type.caption),
        const SizedBox(height: 12),
        for (final member in data.members.values)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              KitRadioChoice(
                _displayNames[member.id]!,
                checked: _member == member.id,
                onTap: () => setState(() => _member = member.id),
              ),
              if (_homonyms.contains(member.id))
                Padding(
                  padding: const EdgeInsetsDirectional.only(
                    start: 26,
                    bottom: 8,
                  ),
                  child: KitFormattedAmount(
                    key: ValueKey('tricount-identity-balance-${member.id}'),
                    amount: _balance(data, member.id),
                    style: type.caption,
                  ),
                ),
            ],
          ),
      ],
      _ImportStep.creating => [
        ..._status(context, t.tricountCreating),
        const SizedBox(height: 16),
        Text(_committing ? t.tricountCommitting : t.tricountCanCancel),
      ],
      _ImportStep.failed => [
        _heading(context, switch (_createFailure) {
          TricountImportFailure.unknown => t.tricountUnknown,
          TricountImportFailure.limits => t.tricountLimits,
          _ => t.tricountFailed,
        }, size: 26),
        if (_createFailure != TricountImportFailure.unknown) ...[
          const SizedBox(height: 16),
          Text(t.tricountNoGroup),
        ],
      ],
      _ImportStep.done => [
        const Align(alignment: Alignment.centerLeft, child: KitCheckIcon()),
        const SizedBox(height: 12),
        _heading(context, t.tricountDone, size: 28),
        const SizedBox(height: 8),
        Text(data!.title, style: type.style(18, weight: 700)),
        Text(
          t.tricountCopied(data.members.length, data.rows.length),
          style: type.caption,
        ),
        const SizedBox(height: 16),
        if (data.rows.isNotEmpty) ...[
          Text(t.tricountAuthored),
          const SizedBox(height: 8),
        ],
        Text(t.tricountOriginal),
        if (data.hasSkippedRows) ...[
          const SizedBox(height: 16),
          _TricountNotice(t.tricountSkipped(data.skipped.length)),
        ],
        if (_adjusted > 0 ||
            data.titleAdjusted ||
            data.members.values.any((member) => member.nameAdjusted))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(t.tricountLabels, style: type.caption),
          ),
      ],
    };
    final skipped = _step == _ImportStep.preview
        ? data!.skipped
        : const <TricountSkippedRow>[];
    final bottom = _step != _ImportStep.preview
        ? const <Widget>[]
        : [
            const SizedBox(height: 18),
            const _TricountRule(),
            const SizedBox(height: 12),
            _heading(
              context,
              data!.hasSkippedRows
                  ? t.tricountPartialBalances
                  : t.tricountBalances,
            ),
            const SizedBox(height: 4),
            if (!data.hasSkippedRows && data.rows.isNotEmpty)
              Text(t.tricountCompare, style: type.caption),
            if (!data.hasSkippedRows &&
                data.rows.isNotEmpty &&
                data.balances.values.every((amount) => amount == BigInt.zero))
              Text(t.tricountZero, style: type.caption),
            for (final member in data.members.values)
              _TricountBalanceRow(
                _displayNames[member.id]!,
                _balance(data, member.id),
              ),
          ];
    final controls = switch (_step) {
      _ImportStep.link => const <Widget>[],
      _ImportStep.fetching || _ImportStep.creating => [
        KitTextControl(
          t.tricountCancel,
          secondary: true,
          onTap: _committing ? null : _close,
        ),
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
        KitTextControl(t.tricountClose, onTap: _close),
        if (_createFailure != TricountImportFailure.unknown)
          KitTextControl(
            t.tricountRetry,
            primary: true,
            onTap: () => unawaited(_create()),
          ),
      ],
      _ImportStep.done => [
        KitTextControl(t.tricountOpen, onTap: _close),
        if (data!.members.length > 1)
          KitTextControl(
            t.tricountInvite,
            primary: true,
            onTap: () => _close(invite: true),
          ),
      ],
    };
    final height = MediaQuery.sizeOf(context).height;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return PopScope(
      canPop:
          !_committing &&
          _step != _ImportStep.done &&
          _step != _ImportStep.creating &&
          !backWithinPreview,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_step == _ImportStep.done || _step == _ImportStep.creating) {
          _close();
        } else if (backWithinPreview) {
          back?.call();
        }
      },
      child: Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: SizedBox(
          height: (height - 48 - keyboard).clamp(160, height).toDouble(),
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
                  onBack: back,
                  onDismiss: _close,
                ),
              Expanded(
                child: ListView.builder(
                  key: ValueKey(_step),
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  itemCount: top.length + skipped.length + bottom.length,
                  itemBuilder: (context, index) {
                    final body = index < top.length
                        ? top[index]
                        : index < top.length + skipped.length
                        ? _skipped(context, skipped[index - top.length])
                        : bottom[index - top.length - skipped.length];
                    return body;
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

  KitAmount _balance(TricountPreview data, String id) =>
      kitAmount(data.balances[id]!, Pocket.fiat(data.currency), signed: true);

  Widget _heading(BuildContext context, String label, {double size = 18}) =>
      Semantics(
        header: true,
        child: Text(
          label,
          style: KitTheme.typeOf(context).style(size, weight: 800),
        ),
      );

  List<Widget> _status(BuildContext context, String title) => [
    Semantics(liveRegion: true, child: _heading(context, title, size: 26)),
    const SizedBox(height: 16),
    Align(
      alignment: Alignment.centerLeft,
      child: KitActivity(color: KitTheme.colorsOf(context).ink),
    ),
  ];

  Widget _skipped(BuildContext context, TricountSkippedRow row) {
    final t = _l10n(context);
    final day = row.date?.calendarDay;
    return KitSummaryRow.labelValue(
      title: row.title ?? t.tricountSourceRow(row.sourceIndex),
      value: [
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
    );
  }
}

class _TricountRule extends StatelessWidget {
  const _TricountRule();

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 1,
    child: ColoredBox(color: KitTheme.colorsOf(context).hairline),
  );
}

// This treatment matches the approved Kit-themed prototype notice.
class _TricountNotice extends StatelessWidget {
  const _TricountNotice(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border(
        left: BorderSide(width: 2, color: KitTheme.colorsOf(context).ink),
      ),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 0, 6),
      child: Text(text, style: KitTheme.typeOf(context).style(15, weight: 700)),
    ),
  );
}

class _TricountBalanceRow extends StatelessWidget {
  const _TricountBalanceRow(this.name, this.amount);
  final String name;
  final KitAmount amount;

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final scaler = MediaQuery.textScalerOf(context);
    final title = Text(name, style: type.body);
    final value = KitFormattedAmount(amount: amount, keepWhole: true);
    final amountPainter = TextPainter(
      text: TextSpan(
        text: amount.plainTextFor(
          KitTheme.bitcoinUnitOf(context),
          decimalSeparator: KitTheme.stringsOf(context).decimalSeparator,
        ),
        style: type.style(16, weight: 700),
      ),
      textDirection: Directionality.of(context),
      textScaler: scaler,
    )..layout();
    final amountWidth = amountPainter.width.ceilToDouble() + 4;
    amountPainter.dispose();
    return Semantics(
      label: '$name, ${amount.spokenIn(context)}',
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: LayoutBuilder(
            builder: (_, bounds) =>
                scaler.scale(16) > 21 || bounds.maxWidth - amountWidth < 148
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [title, value],
                  )
                : Row(
                    children: [
                      Expanded(child: title),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: amountWidth,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: value,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
