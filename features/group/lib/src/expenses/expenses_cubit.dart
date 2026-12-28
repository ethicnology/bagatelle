import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:flutter/widgets.dart';
import 'package:ledger/ledger.dart';
import 'package:pay/pay.dart';
import 'package:primitives/primitives.dart';

import '../amounts.dart';
import '../l10n/app_localizations.dart';
import '../workspace.dart';

typedef ExpenseDraft = ({
  Pocket pocket,
  ExpenseKind kind,
  String digits,
  MemberId payer,
  Map<MemberId, int> weights,
  MemberId? beneficiary,
  ExpenseCategory category,
  SplitMode mode,
  Map<MemberId, String> exact,
  Map<MemberId, String> percentages,
  Set<MemberId> excludedFromPercentage,
  int time,
  WirePaymentEvidence? evidence,
  RateSnapshot? quote,
  bool checkedQuote,
  String? message,
  bool saving,
  int labelRevision,
});

String _decimalSeparator(BagatelleLocalizations? l10n) =>
    numberSeparatorsForLocale(l10n?.localeName ?? 'fr').decimalSeparator;

final class ExpensesCubit extends Cubit<ExpenseDraft> {
  ExpensesCubit(
    this.workspace,
    this.group, {
    required this._fiat,
    required Pocket pocket,
    required MemberId payer,
    required Map<MemberId, LedgerMemberSpec> members,
    this.editing,
    ProjectedExpense? duplicate,
    this.policy = AccountingPolicy.twoPocketFiatPreserved,
    GroupProjection? projection,
    this.authorPublicKey,
    this.evidenceOpenings = const {},
    BitcoinUnit bitcoinUnit = BitcoinUnit.sats,
    BagatelleLocalizations? l10n,
  }) : _members = Map.of(members),
       _bitcoinUnit = bitcoinUnit,
       _l10n = l10n ?? lookupBagatelleLocalizations(const Locale('fr')),
       _source = editing ?? duplicate,
       _projection = projection,
       _previewClock = projection == null
           ? null
           : workspace.nextClock(projection),
       super((
         pocket: (editing ?? duplicate)?.expense.pocket ?? pocket,
         kind: (editing ?? duplicate)?.expense.kind ?? ExpenseKind.expense,
         digits: (editing ?? duplicate) == null
             ? ''
             : formatAmountDraft(
                 (editing ?? duplicate)!.expense.amount,
                 (editing ?? duplicate)!.expense.pocket,
                 bitcoinUnit: bitcoinUnit,
                 decimalSeparator: _decimalSeparator(l10n),
               ),
         payer: (editing ?? duplicate)?.expense.payerId ?? payer,
         weights: Map.unmodifiable(
           (editing ?? duplicate) == null
               ? members.map((id, spec) => MapEntry(id, spec.defaultWeight))
               : {
                   for (final s in (editing ?? duplicate)!.expense.participants)
                     s.memberId: s.weight,
                 },
         ),
         beneficiary:
             (editing ?? duplicate)?.expense.kind == ExpenseKind.advance
             ? (editing ?? duplicate)!.expense.participants.single.memberId
             : null,
         category: (editing ?? duplicate)?.category ?? ExpenseCategory.general,
         mode: _originalMode((editing ?? duplicate)?.expense),
         exact: {
           if ((editing ?? duplicate)?.expense case final expense?)
             for (final share in expense.participants)
               if (share.exactShareOverride case final value?)
                 share.memberId: formatAmountDraft(
                   value,
                   expense.pocket,
                   bitcoinUnit: bitcoinUnit,
                   decimalSeparator: _decimalSeparator(l10n),
                 ),
         },
         percentages: {
           if (_originalMode((editing ?? duplicate)?.expense) ==
               SplitMode.percentages)
             for (final share in (editing ?? duplicate)!.expense.participants)
               share.memberId: formatPercentageDigits(
                 share.weight,
                 decimalSeparator: _decimalSeparator(l10n),
               ),
         },
         excludedFromPercentage: {
           if (_originalMode((editing ?? duplicate)?.expense) ==
               SplitMode.percentages)
             for (final id in members.keys)
               if (!(editing ?? duplicate)!.expense.participants.any(
                 (share) => share.memberId == id,
               ))
                 id,
         },
         time: editing?.expense.occurredAtUtcMinute ?? workspace.nowMinute,
         evidence: editing?.expense.evidence,
         quote: editing?.t0Rate,
         checkedQuote: editing?.t0Rate != null,
         message: null,
         saving: false,
         labelRevision: 0,
       )) {
    _initial = state;
  }

  final GroupWorkspace workspace;
  final GroupId group;
  final Currency _fiat;
  final Map<MemberId, LedgerMemberSpec> _members;
  final ProjectedExpense? editing;
  final ProjectedExpense? _source;
  final Map<CommitmentFieldId, FieldOpening> evidenceOpenings;
  final AccountingPolicy policy;
  final String? authorPublicKey;
  final BagatelleLocalizations _l10n;
  GroupProjection? _projection;
  CoarseHlc? _previewClock;

  late final ExpenseDraft _initial;

  bool get hasDraftChanges {
    final draft = state;
    bool sameMap<K, V>(Map<K, V> a, Map<K, V> b) =>
        a.length == b.length &&
        a.entries.every((entry) => b[entry.key] == entry.value);
    final initialOtherDigits = _initial.digits.split(RegExp(r'[,.]')).first;
    final cachedChanges =
        _digitsByPocket.entries.any(
          (entry) =>
              entry.key != draft.pocket &&
              entry.value != initialOtherDigits &&
              entry.value.isNotEmpty,
        ) ||
        _exactByPocket.entries.any(
          (entry) =>
              entry.key != draft.pocket &&
              entry.value.values.any((text) => text.isNotEmpty),
        );
    return cachedChanges ||
        draft.pocket != _initial.pocket ||
        draft.kind != _initial.kind ||
        draft.digits != _initial.digits ||
        draft.payer != _initial.payer ||
        draft.beneficiary != _initial.beneficiary ||
        draft.category != _initial.category ||
        draft.mode != _initial.mode ||
        draft.time != _initial.time ||
        draft.evidence != _initial.evidence ||
        !sameMap(draft.weights, _initial.weights) ||
        !sameMap(draft.exact, _initial.exact) ||
        !sameMap(draft.percentages, _initial.percentages) ||
        draft.excludedFromPercentage.length !=
            _initial.excludedFromPercentage.length ||
        !draft.excludedFromPercentage.containsAll(
          _initial.excludedFromPercentage,
        );
  }

  static SplitMode _originalMode(ExpenseRevision? expense) {
    final shares = expense?.participants;
    if (shares == null) return SplitMode.equal;
    if (shares.every((s) => s.exactShareOverride != null)) {
      return SplitMode.exactAmounts;
    }
    if (shares.every(
          (s) => s.exactShareOverride == null && s.weight <= 10000,
        ) &&
        shares.fold(0, (total, s) => total + s.weight) == 10000) {
      return SplitMode.percentages;
    }
    return shares.every((s) => s.weight == 1 && s.exactShareOverride == null)
        ? SplitMode.equal
        : SplitMode.parts;
  }

  void _update({
    Pocket? pocket,
    ExpenseKind? kind,
    String? digits,
    MemberId? payer,
    Map<MemberId, int>? weights,
    MemberId? beneficiary,
    ExpenseCategory? category,
    SplitMode? mode,
    Map<MemberId, String>? exact,
    Map<MemberId, String>? percentages,
    Set<MemberId>? excludedFromPercentage,
    int? time,
    WirePaymentEvidence? evidence,
    bool clearEvidence = false,
    RateSnapshot? quote,
    bool restoreQuote = false,
    bool? checkedQuote,
    String? message,
    bool? saving,
    int? labelRevision,
  }) {
    if (isClosed || state.saving && saving == null && labelRevision == null) {
      return;
    }
    final invalidateRate =
        (pocket != null && pocket != state.pocket) ||
        (time != null && time != state.time);
    emit((
      pocket: pocket ?? state.pocket,
      kind: kind ?? state.kind,
      digits: digits ?? state.digits,
      payer: payer ?? state.payer,
      weights: weights == null ? state.weights : Map.unmodifiable(weights),
      beneficiary: beneficiary ?? state.beneficiary,
      category: category ?? state.category,
      mode: mode ?? state.mode,
      exact: exact == null ? state.exact : Map.unmodifiable(exact),
      percentages: percentages == null
          ? state.percentages
          : Map.unmodifiable(percentages),
      excludedFromPercentage: excludedFromPercentage == null
          ? state.excludedFromPercentage
          : Set.unmodifiable(excludedFromPercentage),
      time: time ?? state.time,
      evidence: clearEvidence ? null : evidence ?? state.evidence,
      quote: restoreQuote
          ? quote
          : invalidateRate
          ? null
          : quote ?? state.quote,
      checkedQuote: checkedQuote ?? !invalidateRate && state.checkedQuote,
      message: message,
      saving: saving ?? state.saving,
      labelRevision: labelRevision ?? state.labelRevision,
    ));
  }

  void setDigits(String digits) => _update(digits: digits);
  void finishBeforeGroupSwitch() => _update(
    message: _l10n.finishExpenseBeforeGroupSwitch,
    saving: state.saving,
  );
  void setPayer(MemberId payer) => _update(payer: payer);
  void setKind(ExpenseKind kind) => _update(kind: kind);
  void setCategory(ExpenseCategory category) => _update(category: category);
  void setTime(int minute) => _update(time: minute);
  void setMode(SplitMode mode, {bool seedPercentages = false}) {
    if (mode == SplitMode.percentages &&
        seedPercentages &&
        state.percentages.isEmpty &&
        included.isNotEmpty) {
      final initial = _divideEqually(BigInt.from(10000), included);
      _update(
        mode: mode,
        percentages: {
          for (final entry in initial.entries)
            entry.key: formatPercentageDigits(
              entry.value.toInt(),
              decimalSeparator: _decimalSeparator(_l10n),
            ),
        },
        excludedFromPercentage: _members.keys.toSet().difference(included),
      );
      return;
    }
    _update(mode: mode);
  }

  void setExact(MemberId id, String raw) =>
      _update(exact: {...state.exact, id: raw});
  void setPercentage(MemberId id, String raw) =>
      _update(percentages: {...state.percentages, id: raw});
  void setBeneficiary(MemberId id) => _update(beneficiary: id);
  void participantError() => _update(message: _l10n.participantAddError);

  ({
    ExpenseDraft draft,
    BitcoinUnit unit,
    Map<Pocket, String> digits,
    Map<Pocket, Map<MemberId, String>> exact,
  })?
  _splitBefore;
  int _splitRevision = 0;

  void openSplit() {
    if (state.saving) return;
    _splitRevision++;
    _splitAddedMembers.clear();
    _splitBefore = (
      draft: state,
      unit: _bitcoinUnit,
      digits: Map.of(_digitsByPocket),
      exact: Map.of(_exactByPocket),
    );
  }

  void closeSplit(bool applied) {
    if (state.saving) return;
    final snapshot = _splitBefore;
    _splitRevision++;
    _splitBefore = null;
    final added = _splitAddedMembers.toList();
    _splitAddedMembers.clear();
    if (snapshot == null || applied) return;
    final before = snapshot.draft;
    final sameQuoteKey =
        state.pocket == before.pocket && state.time == before.time;
    final keepCurrentQuote = sameQuoteKey && state.checkedQuote;
    String restoreSats(String text) => snapshot.unit == _bitcoinUnit
        ? text
        : convertBitcoinDraft(
            text,
            from: snapshot.unit,
            to: _bitcoinUnit,
            decimalSeparator: _decimalSeparator(_l10n),
          );
    Map<MemberId, String> restoreExact(
      Pocket pocket,
      Map<MemberId, String> shares,
    ) => pocket == Pocket.sats
        ? shares.map((id, text) => MapEntry(id, restoreSats(text)))
        : shares;
    _digitsByPocket
      ..clear()
      ..addEntries(
        snapshot.digits.entries.map(
          (entry) => MapEntry(
            entry.key,
            entry.key == Pocket.sats ? restoreSats(entry.value) : entry.value,
          ),
        ),
      );
    _exactByPocket
      ..clear()
      ..addEntries(
        snapshot.exact.entries.map(
          (entry) => MapEntry(entry.key, restoreExact(entry.key, entry.value)),
        ),
      );
    _update(
      pocket: before.pocket,
      digits: before.pocket == Pocket.sats
          ? restoreSats(before.digits)
          : before.digits,
      time: before.time,
      evidence: before.evidence,
      clearEvidence: before.evidence == null,
      quote: keepCurrentQuote ? state.quote : before.quote,
      checkedQuote: keepCurrentQuote || before.checkedQuote,
      restoreQuote: true,
      mode: before.mode,
      weights: {
        ...before.weights,
        for (final id in added) id: _members[id]!.defaultWeight,
      },
      exact: restoreExact(before.pocket, before.exact),
      percentages: before.percentages,
      excludedFromPercentage: before.excludedFromPercentage,
      message: before.message,
    );
    if (!sameQuoteKey) unawaited(refreshQuote());
  }

  final _splitAddedMembers = <MemberId>{};

  Future<MemberId> addParticipant(String name) async {
    if (state.saving) throw StateError('The expense is being saved');
    final id = await workspace.addOpenMember(group, name);
    final projection = await workspace.project(group);
    _projection = projection;
    _previewClock = workspace.nextClock(projection);
    _members[id] = projection.members[id]!;
    if (_splitBefore != null) _splitAddedMembers.add(id);
    _update(weights: {...state.weights, id: 1});
    return id;
  }

  Map<MemberId, int> get defaults =>
      _members.map((id, spec) => MapEntry(id, spec.defaultWeight));

  MemberId? get beneficiary =>
      state.beneficiary != state.payer && state.beneficiary != null
      ? state.beneficiary
      : _members.keys.where((id) => id != state.payer).firstOrNull;

  void setWeight(MemberId id, int weight) {
    _update(weights: {...state.weights, id: weight});
  }

  void resetWeights() => _update(weights: defaults);
  void clearWeights() => _update(weights: {});

  final _digitsByPocket = <Pocket, String>{};
  final _exactByPocket = <Pocket, Map<MemberId, String>>{};

  void _rememberPocketDraft() {
    _digitsByPocket[state.pocket] = state.digits;
    _exactByPocket[state.pocket] = state.exact;
  }

  void togglePocket() {
    if (state.saving) return;
    final pocket = state.pocket == Pocket.sats
        ? Pocket.fiat(_fiat)
        : Pocket.sats;
    final digits = state.digits;
    _rememberPocketDraft();
    _update(
      pocket: pocket,
      digits: _digitsByPocket[pocket] ?? digits.split(RegExp(r'[,.]')).first,
      exact: _exactByPocket[pocket] ?? const {},
      clearEvidence: true,
    );
  }

  Future<void> refreshQuote() async {
    final pocket = state.pocket;
    final time = state.time;
    if (pocket == Pocket.sats || state.checkedQuote) return;
    final quote = await historicalRate(workspace, pocket.currency, time);
    if (!isClosed && pocket == state.pocket && time == state.time) {
      _update(quote: quote, checkedQuote: true);
    }
  }

  BitcoinUnit _bitcoinUnit;
  BitcoinUnit get bitcoinUnit => _bitcoinUnit;

  void setBitcoinUnit(BitcoinUnit unit) {
    if (state.saving || _bitcoinUnit == unit) return;
    final from = _bitcoinUnit;
    _bitcoinUnit = unit;
    final separator = _decimalSeparator(_l10n);
    String convert(String text) => convertBitcoinDraft(
      text,
      from: from,
      to: unit,
      decimalSeparator: separator,
    );
    Map<MemberId, String> convertShares(Map<MemberId, String> shares) =>
        shares.map((member, digits) => MapEntry(member, convert(digits)));
    if (_digitsByPocket[Pocket.sats] case final cached?) {
      _digitsByPocket[Pocket.sats] = convert(cached);
    }
    if (_exactByPocket[Pocket.sats] case final cached?) {
      _exactByPocket[Pocket.sats] = convertShares(cached);
    }
    if (state.pocket == Pocket.sats) {
      _update(digits: convert(state.digits), exact: convertShares(state.exact));
    }
  }

  KitQuote get equivalent {
    final amount = parseAmount(
      state.digits,
      state.pocket,
      bitcoinUnit: _bitcoinUnit,
    );
    final quote = state.quote;
    if (amount == null || quote == null) return (sats: null, finalized: false);
    try {
      return (
        sats: quote.fiatMinorToSatsExact(
          amount,
          fiatDecimals: state.pocket.decimals,
        ),
        finalized: quote.finality == RateFinality.finalized,
      );
    } on ArgumentError {
      return (sats: null, finalized: false);
    }
  }

  Future<String?> pasteInvoice(String text) async {
    if (state.saving) return null;
    final revision = _splitRevision;
    final journal = await workspace.ledger.readOps(group);
    if (isClosed || state.saving || revision != _splitRevision) return null;
    final hashes = {
      for (final row in journal)
        if (row.op.payload case ExpenseRevision(
          evidence: WireLightningEvidence(:final paymentHash),
        ))
          paymentHash,
    };
    final parsed = const Bolt11PasteExtractor().extract(
      text,
      now: workspace.clock(),
      existingPaymentHashes: hashes,
    );
    final status = invoiceMessage(parsed.status, _l10n);
    if (parsed.status == Bolt11PasteStatus.valid ||
        parsed.status == Bolt11PasteStatus.expiredPastReceipt) {
      final switching = state.pocket != Pocket.sats;
      if (switching) _rememberPocketDraft();
      _update(
        pocket: Pocket.sats,
        digits: formatAmountDraft(
          parsed.suggestedSats!,
          Pocket.sats,
          bitcoinUnit: _bitcoinUnit,
          decimalSeparator: _decimalSeparator(_l10n),
        ),
        exact: switching ? _exactByPocket[Pocket.sats] ?? const {} : null,
        time: CoarseHlc.utcMinute(parsed.timestampUtc!),
        evidence: WireLightningEvidence(
          paymentHash: parsed.paymentHash!,
          amountMsat: parsed.amountMsat,
        ),
        message: status,
      );
      return parsed.sanitizedMemo;
    }
    _update(message: status);
    return null;
  }

  static final _percentPocket = Pocket.fiat(Currency.eur);

  Set<MemberId> get included => {
    for (final item in state.weights.entries)
      if (item.value > 0) item.key,
  };

  Set<MemberId> get splitParticipants => state.mode == SplitMode.percentages
      ? _members.keys.toSet().difference(state.excludedFromPercentage)
      : included;

  void toggleSplitParticipant(MemberId id) {
    if (state.mode == SplitMode.percentages) {
      final excluded = Set<MemberId>.of(state.excludedFromPercentage);
      if (!excluded.remove(id)) excluded.add(id);
      _update(excludedFromPercentage: excluded);
    } else {
      setWeight(id, included.contains(id) ? 0 : _members[id]!.defaultWeight);
    }
  }

  bool get exactInputsValid => included.every((id) {
    final raw = state.exact[id] ?? '';
    return raw.trim().isEmpty ||
        parseAmount(
              raw,
              state.pocket,
              allowZero: true,
              bitcoinUnit: _bitcoinUnit,
            ) !=
            null;
  });

  Map<MemberId, BigInt> get exactAmounts => {
    for (final id in included)
      id:
          parseAmount(
            state.exact[id] ?? '',
            state.pocket,
            allowZero: true,
            bitcoinUnit: _bitcoinUnit,
          ) ??
          BigInt.zero,
  };

  Map<MemberId, int?> get percentages => {
    for (final id in _members.keys)
      id: state.excludedFromPercentage.contains(id)
          ? 0
          : _points(state.percentages[id] ?? ''),
  };

  static int? _points(String raw) {
    if (raw.trim().isEmpty) return 0;
    final points = parseAmount(raw, _percentPocket, allowZero: true);
    return points == null || points > BigInt.from(10000)
        ? null
        : points.toInt();
  }

  BigInt? get remaining {
    final total = parseAmount(
      state.digits,
      state.pocket,
      bitcoinUnit: _bitcoinUnit,
    );
    return total == null
        ? null
        : SplitCalculator.remainingToAllocate(
            totalAmount: total,
            exactByMember: exactAmounts,
          );
  }

  int? get percentageRemainder {
    final points = percentages.values;
    return points.contains(null)
        ? null
        : 10000 - points.fold(0, (sum, point) => sum + point!);
  }

  Map<MemberId, BigInt> _divideEqually(BigInt total, Set<MemberId> selected) =>
      SplitCalculator.previewMemberAmounts(
        allocationScopeId: group.toHex(),
        totalAmount: total,
        participants: SplitCalculator.compileShares(
          mode: SplitMode.equal,
          totalAmount: total,
          orderedMembers: _members.keys.toList(),
          included: selected,
        ),
      );

  void distributeRemaining() {
    final selected = splitParticipants;
    if (state.saving || selected.isEmpty) return;
    switch (state.mode) {
      case SplitMode.exactAmounts:
        final left = remaining;
        if (!exactInputsValid || left == null || left <= BigInt.zero) return;
        final entered = exactAmounts;
        _update(
          exact: {
            ...state.exact,
            for (final entry in _divideEqually(left, selected).entries)
              entry.key: formatAmountDraft(
                entered[entry.key]! + entry.value,
                state.pocket,
                bitcoinUnit: _bitcoinUnit,
                decimalSeparator: _decimalSeparator(_l10n),
              ),
          },
        );
      case SplitMode.percentages:
        final left = percentageRemainder;
        if (left == null || left <= 0) return;
        final points = percentages;
        _update(
          percentages: {
            ...state.percentages,
            for (final entry in _divideEqually(
              BigInt.from(left),
              selected,
            ).entries)
              entry.key: formatPercentageDigits(
                points[entry.key]! + entry.value.toInt(),
                decimalSeparator: _decimalSeparator(_l10n),
              ),
          },
        );
      case SplitMode.equal || SplitMode.parts:
        return;
    }
  }

  List<ExpenseShareSpec>? get _unchangedLegacyShares {
    final source = _source?.expense;
    final legacy = source?.participants;
    if (state.kind == ExpenseKind.advance ||
        state.mode != SplitMode.parts ||
        source?.pocket != state.pocket ||
        legacy == null ||
        !legacy.any((share) => share.exactShareOverride != null) ||
        !legacy.any((share) => share.exactShareOverride == null) ||
        legacy.length != included.length ||
        !legacy.every(
          (share) => state.weights[share.memberId] == share.weight,
        )) {
      return null;
    }
    return legacy;
  }

  BigInt _fixedTotal(List<ExpenseShareSpec> legacy) => legacy.fold(
    BigInt.zero,
    (total, share) => total + (share.exactShareOverride ?? BigInt.zero),
  );

  bool get fixedSharesExceedTotal {
    final legacy = _unchangedLegacyShares;
    final amount = parseAmount(
      state.digits,
      state.pocket,
      bitcoinUnit: _bitcoinUnit,
    );
    return legacy != null && amount != null && _fixedTotal(legacy) > amount;
  }

  List<ExpenseShareSpec>? get shares {
    final amount = parseAmount(
      state.digits,
      state.pocket,
      bitcoinUnit: _bitcoinUnit,
    );
    if (amount == null) return null;
    if (state.kind == ExpenseKind.advance) {
      return beneficiary == null
          ? null
          : [ExpenseShareSpec(memberId: beneficiary!)];
    }
    try {
      if (state.mode == SplitMode.percentages) {
        final points = percentages;
        if (points.containsValue(null)) return null;
        final nonzero = {
          for (final entry in points.entries)
            if (entry.value case final value? when value > 0) entry.key: value,
        };
        return SplitCalculator.compileShares(
          mode: state.mode,
          totalAmount: amount,
          orderedMembers: _members.keys.toList(),
          included: nonzero.keys.toSet(),
          basisPointsByMember: nonzero,
        );
      }
      if (state.mode == SplitMode.exactAmounts && !exactInputsValid) {
        return null;
      }
      if (_unchangedLegacyShares case final legacy?) {
        return _fixedTotal(legacy) <= amount ? legacy : null;
      }
      return SplitCalculator.compileShares(
        mode: state.mode,
        totalAmount: amount,
        orderedMembers: _members.keys.toList(),
        included: included,
        partsByMember: state.weights,
        exactByMember: exactAmounts,
      );
    } on ArgumentError {
      return null;
    }
  }

  bool get canSave => !state.saving && shares != null;

  FieldOpening? _opening;
  String? _labelCommitment;
  int _labelRevision = 0;
  Future<void>? _labelUpdate;

  Future<void> _setLabel(String label) {
    final revision = ++_labelRevision;
    return _labelUpdate = () async {
      final text = sanitizeNote(label);
      final opening = text.trim().isEmpty
          ? null
          : FieldOpening.fresh(fieldId: CommitmentFieldId.label, value: text);
      final commitment = opening == null
          ? null
          : await CommitmentManager.computeCommitmentHex(opening);
      if (!isClosed && revision == _labelRevision) {
        _opening = opening;
        _labelCommitment = commitment;
        _update(labelRevision: revision, message: state.message);
      }
    }();
  }

  String? _lastLabel;
  Future<void> updateLabel(String label) =>
      state.saving ? Future.value() : _updateLabel(label);

  Future<void> _updateLabel(String label) {
    if (_lastLabel != label) {
      _lastLabel = label;
      return _setLabel(label);
    }
    return _labelUpdate ?? Future<void>.value();
  }

  ExpenseRevision _payload(
    ExpenseDraft draft,
    List<ExpenseShareSpec> shares, {
    BigInt? capturedAmount,
  }) {
    final amount =
        capturedAmount ??
        parseAmount(draft.digits, draft.pocket, bitcoinUnit: _bitcoinUnit)!;
    if (editing case final previous?) {
      return ExpenseUpdated(
        targetExpenseOpId: previous.rootOpId,
        replacesOpId: previous.effectiveOpId,
        kind: draft.kind,
        pocket: draft.pocket,
        amount: amount,
        payerId: draft.payer,
        participants: shares,
        occurredAtUtcMinute: draft.time,
        category: draft.category,
        t0Rate: draft.quote,
        labelCommitmentHex: _labelCommitment,
        evidence: draft.evidence,
      );
    }
    return ExpenseAdded(
      kind: draft.kind,
      pocket: draft.pocket,
      amount: amount,
      payerId: draft.payer,
      participants: shares,
      occurredAtUtcMinute: draft.time,
      category: draft.category,
      t0Rate: draft.quote,
      labelCommitmentHex: _labelCommitment,
      evidence: draft.evidence,
    );
  }

  ({Pocket pocket, Map<MemberId, BigInt> amounts})? get preview {
    final inputs = shares;
    if (inputs == null) {
      return state.mode == SplitMode.percentages &&
              state.kind != ExpenseKind.advance
          ? _partialPercentagePreview()
          : null;
    }
    try {
      return _previewPayload(_payload(state, inputs));
    } on ArgumentError {
      return null;
    }
  }

  ({Pocket pocket, Map<MemberId, BigInt> amounts})? _previewPayload(
    ExpenseRevision payload,
  ) {
    final projection = _projection;
    final author = authorPublicKey;
    final clock = _previewClock;
    if (projection == null || author == null || clock == null) {
      return null;
    }
    try {
      final op = OpId.hash(
        LedgerOpCodec.encodeUnsignedCore(
          groupId: group,
          causalParents: projection.appliedTips,
          hlc: clock,
          authorXOnlyPubkeyHex: author,
          payload: payload,
        ),
      );
      final convert =
          policy == AccountingPolicy.satsStandardAtT0 &&
          payload.pocket != Pocket.sats &&
          payload.t0Rate?.finality == RateFinality.finalized;
      return (
        pocket: convert ? Pocket.sats : payload.pocket,
        amounts: SplitCalculator.previewMemberAmounts(
          allocationScopeId: op.toHex(),
          totalAmount: payload.amount,
          participants: payload.participants,
          expensePocket: payload.pocket,
          policy: convert ? policy : AccountingPolicy.twoPocketFiatPreserved,
          t0Rate: payload.t0Rate,
        ),
      );
    } on ArgumentError {
      return null;
    }
  }

  ({Pocket pocket, Map<MemberId, BigInt> amounts})?
  _partialPercentagePreview() {
    final pocket = state.pocket;
    final amount = parseAmount(state.digits, pocket, bitcoinUnit: _bitcoinUnit);
    if (amount == null) return null;
    final frozen = equivalent;
    final sats = policy == AccountingPolicy.satsStandardAtT0 && frozen.finalized
        ? frozen.sats
        : null;
    final total = sats ?? amount;
    // Until the split is complete, show each entered fraction of the total.
    // A complete split uses the canonical operation and its exact rounding.
    return (
      pocket: sats == null ? pocket : Pocket.sats,
      amounts: {
        for (final entry in percentages.entries)
          if (entry.value case final value?)
            entry.key:
                (total * BigInt.from(value) + BigInt.from(5000)) ~/
                BigInt.from(10000),
      },
    );
  }

  Future<SignedLedgerOp?> save(String label) async {
    final inputs = shares;
    if (state.saving || inputs == null) return null;
    final draft = state;
    final amount = parseAmount(
      draft.digits,
      draft.pocket,
      bitcoinUnit: _bitcoinUnit,
    )!;
    _update(saving: true);
    try {
      await _updateLabel(label);
      final payload = _payload(draft, inputs, capturedAmount: amount);
      final reviewed = _previewPayload(payload);
      final openings = {
        if (draft.evidence case CommittedRefEvidence(:final fieldId))
          fieldId: ?evidenceOpenings[fieldId],
        CommitmentFieldId.label: ?_opening,
      };
      final maxAttempts = editing == null ? 3 : 1;
      for (var attempt = 0; attempt < maxAttempts; attempt++) {
        try {
          final result = await workspace.append(
            group,
            payload,
            openings: openings,
            expenseFrontier: _projection,
            expenseClock: _previewClock,
          );
          _update(saving: false);
          return result;
        } on ExpenseFrontierChanged {
          final current = await workspace.project(group);
          _projection = current;
          _previewClock = workspace.nextClock(current);
          final renewed = _previewPayload(payload);
          if (reviewed != null &&
              (renewed == null ||
                  renewed.pocket != reviewed.pocket ||
                  renewed.amounts.length != reviewed.amounts.length ||
                  reviewed.amounts.entries.any(
                    (entry) => renewed.amounts[entry.key] != entry.value,
                  ))) {
            rethrow;
          }
          if (attempt == maxAttempts - 1) rethrow;
        }
      }
      return null;
    } on StaleExpenseEdit {
      _update(saving: false, message: _l10n.staleExpenseEdit);
      return null;
    } on ExpenseFrontierChanged {
      _update(saving: false, message: _l10n.groupChangedRetry);
      return null;
    } on Object {
      _update(saving: false, message: _l10n.expenseSaveError);
      return null;
    }
  }

  Future<void> voidExpense(OpId id) async =>
      workspace.append(group, OpVoided(targetOpId: id));

  Future<void> redact(OpId id, CommitmentFieldId field) async =>
      workspace.append(group, EvidenceRedacted(targetOpId: id, fieldId: field));
}

typedef KitQuote = ({BigInt? sats, bool finalized});

Future<RateSnapshot?> historicalRate(
  GroupWorkspace workspace,
  Currency fiat,
  int time, {
  Duration timeout = const Duration(seconds: 3),
}) async {
  try {
    return await workspace.historicalQuote(fiat, time).timeout(timeout);
  } on Object {
    return null;
  }
}

String? invoiceMessage(
  Bolt11PasteStatus status, [
  BagatelleLocalizations? l10n,
]) {
  final t = l10n ?? lookupBagatelleLocalizations(const Locale('fr'));
  return switch (status) {
    Bolt11PasteStatus.valid => null,
    Bolt11PasteStatus.expiredPastReceipt => t.invoiceExpiredReceipt,
    Bolt11PasteStatus.amountless => t.invoiceAmountless,
    Bolt11PasteStatus.badChecksum => t.invoiceBadChecksum,
    Bolt11PasteStatus.badSignature => t.invoiceBadSignature,
    Bolt11PasteStatus.malformed => t.invoiceMalformed,
    Bolt11PasteStatus.testNetworkRejected => t.invoiceTestNetworkRejected,
    Bolt11PasteStatus.duplicateHash => t.invoiceDuplicateHash,
  };
}
