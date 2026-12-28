import 'dart:collection';
import 'dart:math';

import 'package:primitives/primitives.dart';

import 'ledger_op.dart';
import 'split_calculator.dart';

typedef PocketBalances = Map<Pocket, Map<MemberId, BigInt>>;

final class BalanceLine {
  const BalanceLine(this.opId, this.amount);
  final OpId opId;
  final BigInt amount;
}

final class SuggestedTransfer {
  const SuggestedTransfer({
    required this.debtorId,
    required this.creditorId,
    required this.pocket,
    required this.amount,
  });
  final MemberId debtorId;
  final MemberId creditorId;
  final Pocket pocket;
  final BigInt amount;
}

final class ProjectedSettlement {
  const ProjectedSettlement._({
    required this.op,
    required this.evidence,
    required this.evidenceSourceOpId,
    required this.verificationStatus,
    required this.isPosted,
    required this.contestReasonCode,
  });
  final SignedLedgerOp op;
  SettlementRecorded get record => op.payload as SettlementRecorded;
  final WirePaymentEvidence? evidence;

  /// The signed declaration supplying the displayed proof, if one exists.
  final OpId? evidenceSourceOpId;
  final VerificationStatus verificationStatus;
  final bool isPosted;
  final String? contestReasonCode;
}

final class OpenSettlementRequest {
  const OpenSettlementRequest._(this.op, this.remainingAmount);
  final SignedLedgerOp op;
  SettlementRequested get request => op.payload as SettlementRequested;
  final BigInt remainingAmount;
}

/// A projection overlay for a proposed declaration. It does not add an
/// operation, mark a balance posted or alter the original projection.
sealed class RepaymentPreviewResult {
  const RepaymentPreviewResult();
}

enum RepaymentUnavailable implements RepaymentPreviewResult {
  noDraft,
  alreadyPosted,
  disputed,
  inadmissible,
}

final class RepaymentPreview extends RepaymentPreviewResult {
  const RepaymentPreview._(
    this.pocket,
    this.balances,
    this.transfers,
    this.requests, {
    required this.addsPayment,
  });
  final Pocket pocket;
  final Map<MemberId, BigInt> balances;
  final List<SuggestedTransfer> transfers;
  final Map<String, OpenSettlementRequest> requests;
  final bool addsPayment;
}

final class TimeTravelLine {
  const TimeTravelLine._(
    this.opId,
    this.pocket,
    this.originalAmount,
    this.t0Rate,
    this.t0Sats,
    this.currentSats,
  );
  final OpId opId;
  final Pocket pocket;
  final BigInt originalAmount;
  final RateSnapshot? t0Rate;
  final BigInt? t0Sats;
  final BigInt? currentSats;
  BigInt? get savingsSats =>
      t0Sats == null || currentSats == null ? null : t0Sats! - currentSats!;
}

final class ProjectedExpense {
  const ProjectedExpense._({
    required this.rootOpId,
    required this.op,
    required this.createdByMemberId,
    required this.lastEditedByMemberId,
    required this.revisionCount,
    required this.t0Rate,
  });

  final OpId rootOpId;
  final SignedLedgerOp op;
  OpId get effectiveOpId => op.opId;
  ExpenseRevision get expense => op.payload as ExpenseRevision;
  ExpenseCategory get category => expense.category;
  final MemberId createdByMemberId;
  final MemberId? lastEditedByMemberId;

  /// Admitted, unvoided cores in the lineage, including the original.
  final int revisionCount;
  final RateSnapshot? t0Rate;
}

final class GroupProjection {
  GroupProjection._({
    required this.genesis,
    required Set<OpId> appliedTips,
    required this.maxAppliedClock,
    required List<SignedLedgerOp> orderedOps,
    required Set<OpId> pending,
    required Map<MemberId, LedgerMemberSpec> members,
    required Map<MemberId, OpId> aliasSourceOpByMember,
    required Map<Pocket, Map<MemberId, List<BalanceLine>>> lines,
    required PocketBalances stayShares,
    required List<SignedLedgerOp> provisional,
    required Map<OpId, RateSnapshot> winningRates,
    required Map<String, OpenSettlementRequest> requests,
    required Map<OpId, ProjectedSettlement> settlements,
    required Map<OpId, Set<CommitmentFieldId>> redactions,
    required Set<OpId> voided,
    required List<ProjectedExpense> expenses,
    required this._requestOps,
    required this._postedByRequest,
    required this._postings,
  }) : appliedTips = Set.unmodifiable(appliedTips),
       orderedOps = List.unmodifiable(orderedOps),
       pendingMissingParentOpIds = Set.unmodifiable(pending),
       members = Map.unmodifiable(members),
       aliasSourceOpByMember = Map.unmodifiable(aliasSourceOpByMember),
       _lines = Map.unmodifiable(
         lines.map(
           (pocket, byMember) => MapEntry(
             pocket,
             Map<MemberId, List<BalanceLine>>.unmodifiable(
               byMember.map(
                 (member, entries) =>
                     MapEntry(member, List<BalanceLine>.unmodifiable(entries)),
               ),
             ),
           ),
         ),
       ),
       netBalancesByPocket = _freezeBalances(
         lines.map(
           (pocket, byMember) => MapEntry(pocket, {
             for (final member in members.keys)
               member: (byMember[member] ?? const <BalanceLine>[]).fold(
                 BigInt.zero,
                 (total, line) => total + line.amount,
               ),
           }),
         ),
       ),
       stayShareByPocket = _freezeBalances(stayShares),
       provisionalExpenses = List.unmodifiable(provisional),
       finalizedExpenseRates = Map.unmodifiable(winningRates),
       openSettlementRequests = Map.unmodifiable(requests),
       settlements = Map.unmodifiable(settlements),
       contestedSettlements = Map.unmodifiable(
         Map.of(settlements)..removeWhere(
           (_, settlement) =>
               settlement.verificationStatus != VerificationStatus.contested,
         ),
       ),
       redactedFields = Map.unmodifiable(
         redactions.map(
           (id, fields) =>
               MapEntry(id, Set<CommitmentFieldId>.unmodifiable(fields)),
         ),
       ),
       voidedOpIds = Set.unmodifiable(voided),
       expenses = List.unmodifiable(expenses);

  final SignedLedgerOp? genesis;

  /// Maximal admitted operations, following ancestry through rejected cores.
  final Set<OpId> appliedTips;
  final CoarseHlc? maxAppliedClock;
  final List<SignedLedgerOp> orderedOps;
  final Set<OpId> pendingMissingParentOpIds;
  final Map<MemberId, LedgerMemberSpec> members;
  final Map<MemberId, OpId> aliasSourceOpByMember;
  final List<ProjectedExpense> expenses;
  final PocketBalances netBalancesByPocket;
  final PocketBalances stayShareByPocket;
  final List<SignedLedgerOp> provisionalExpenses;
  final Map<OpId, RateSnapshot> finalizedExpenseRates;
  final Map<String, OpenSettlementRequest> openSettlementRequests;
  final Map<OpId, ProjectedSettlement> settlements;
  final Map<OpId, ProjectedSettlement> contestedSettlements;
  final Map<OpId, Set<CommitmentFieldId>> redactedFields;
  final Set<OpId> voidedOpIds;
  final Map<Pocket, Map<MemberId, List<BalanceLine>>> _lines;
  final Map<String, SignedLedgerOp> _requestOps;
  final Map<String, BigInt> _postedByRequest;
  final Map<Object, _SettlementPosting> _postings;

  List<BalanceLine> explainMemberBalance(MemberId member, Pocket pocket) =>
      _lines[pocket]?[member] ?? const [];

  List<SuggestedTransfer> simplifyPocketDebts(Pocket pocket) =>
      _minimumTransfers(pocket, netBalancesByPocket[pocket] ?? const {});

  /// Previews a future declaration signed on the current frontier. It must
  /// use [appliedTips] as parents so all admitted request operations are in
  /// its causal past. Recompute on a new projection if the frontier moves.
  RepaymentPreviewResult previewRepayment(
    SettlementRecorded record, {
    required String? authorPublicKey,
    required Set<OpId> causalParents,
  }) {
    final root = genesis;
    if (root == null ||
        causalParents.length != appliedTips.length ||
        !appliedTips.containsAll(causalParents) ||
        authorPublicKey == null ||
        !_canRecord(
          (root.payload as GroupCreated).accountingPolicy,
          record,
          authorPublicKey == members[record.payerId]?.authorXOnlyPubkeyHex
              ? record.payerId
              : authorPublicKey == members[record.payeeId]?.authorXOnlyPubkeyHex
              ? record.payeeId
              : null,
          members.containsKey,
        )) {
      return RepaymentUnavailable.inadmissible;
    }
    final previous = _postings[_settlementKey(root.groupId, record)];
    final next = _resolveSettlementPosting(
      record,
      hasLiveDeclaration: true,
      disputed: previous?.disputed ?? false,
      causalRequestIds: [?previous?.requestId, ?record.requestId],
      requests: _requestOps,
    );
    if (next.disputed) return RepaymentUnavailable.disputed;
    final addsPayment = previous?.posted != true;
    if (!addsPayment && previous?.requestId == next.requestId) {
      return RepaymentUnavailable.alreadyPosted;
    }
    final balances = Map<MemberId, BigInt>.of(
      netBalancesByPocket[record.pocket] ??
          {for (final member in members.keys) member: BigInt.zero},
    );
    if (addsPayment) {
      for (final (member, delta) in _repaymentDeltas(record)) {
        balances.update(member, (value) => value + delta);
      }
    }
    final paid = Map<String, BigInt>.of(_postedByRequest);
    if (previous?.requestId case final id?) {
      paid.update(id, (value) => value - record.amountDischarged);
    }
    if (next.requestId case final id?) {
      paid.update(
        id,
        (value) => value + record.amountDischarged,
        ifAbsent: () => record.amountDischarged,
      );
    }
    return RepaymentPreview._(
      record.pocket,
      Map.unmodifiable(balances),
      _minimumTransfers(record.pocket, balances),
      Map.unmodifiable(_openRequests(_requestOps, paid, voidedOpIds)),
      addsPayment: addsPayment,
    );
  }

  /// Positive savings mean fewer sats would be needed now than at purchase.
  /// Refund lines subtract from spend. The supplied quote must match a line's
  /// fiat pocket; the method never substitutes a quote from another currency.
  List<TimeTravelLine> timeTravelSummary(RateSnapshot? currentRate) =>
      List.unmodifiable([
        for (final entry in expenses)
          if (entry.expense.kind != ExpenseKind.advance)
            _timeTravelLine(entry, currentRate),
      ]);
}

TimeTravelLine _timeTravelLine(ProjectedExpense entry, RateSnapshot? current) {
  final expense = entry.expense;
  final amount = expense.amount * _direction(expense.kind);
  final sats = expense.pocket == Pocket.sats ? amount : null;
  return TimeTravelLine._(
    entry.effectiveOpId,
    expense.pocket,
    amount,
    entry.t0Rate,
    sats ?? _analyticsSats(expense, entry.t0Rate),
    sats ?? _analyticsSats(expense, current),
  );
}

abstract final class GroupProjector {
  static GroupProjection project(Iterable<SignedLedgerOp> ops) {
    final dag = _Dag(ops);
    final genesis = dag.genesis;
    final created = genesis?.payload as GroupCreated?;
    final membership = _resolveMembership(dag, created);
    final applied = <OpId>{
      if (genesis != null) genesis.opId,
      for (final records in membership.history.values)
        for (final (op, _) in records) op.opId,
      for (final records in membership.aliases.values)
        for (final op in records) op.opId,
    };
    final lineages = <OpId, _ExpenseLineage>{};
    final lineageByRevision = <OpId, _ExpenseLineage>{};
    final expenseAuthors = <OpId, MemberId>{};
    final redacted = <OpId, Set<CommitmentFieldId>>{};
    void stripOpenings(SignedLedgerOp target) {
      final fields = target.commitments.keys;
      if (fields.isNotEmpty) {
        redacted.putIfAbsent(target.opId, () => {}).addAll(fields);
      }
    }

    final requests = <String, SignedLedgerOp>{};
    final declarations =
        <OpId, ({_Settlement settlement, MemberId declarer})>{};
    final settlementKeys = <Object, _Settlement>{};
    final finalizations = <OpId, List<SignedLedgerOp>>{};
    for (final op in dag.ordered) {
      switch (op.payload) {
        case ExpenseRevision(:final payerId, :final participants):
          final author = membership.authorAt(op);
          if (author == null ||
              membership.at(op, payerId) == null ||
              participants.any(
                (share) => membership.at(op, share.memberId) == null,
              )) {
            continue;
          }
          final _ExpenseLineage lineage;
          if (op.payload case ExpenseUpdated(
            :final targetExpenseOpId,
            :final replacesOpId,
          )) {
            final target = lineages[targetExpenseOpId];
            if (target == null ||
                lineageByRevision[replacesOpId] != target ||
                !dag.precedes(replacesOpId, op)) {
              continue;
            }
            lineage = target;
            for (final revision in lineage.revisions) {
              if (dag.precedes(revision.opId, op)) stripOpenings(revision);
            }
          } else {
            lineage = lineages[op.opId] = _ExpenseLineage(op);
          }
          lineage.revisions.add(op);
          lineageByRevision[op.opId] = lineage;
          expenseAuthors[op.opId] = author;
          applied.add(op.opId);
        case ExpenseRateFinalized(:final expenseOpId, :final rateSnapshot):
          final target = lineageByRevision.containsKey(expenseOpId)
              ? dag.byId[expenseOpId]!.payload as ExpenseRevision
              : null;
          if (membership.authorAt(op) != null &&
              target != null &&
              target.pocket != Pocket.sats &&
              target.t0Rate?.finality != RateFinality.finalized &&
              rateSnapshot.finality == RateFinality.finalized &&
              _matchesRate(target.pocket, rateSnapshot) &&
              _withinFinalizationWindow(target, rateSnapshot) &&
              dag.precedes(expenseOpId, op)) {
            finalizations.putIfAbsent(expenseOpId, () => []).add(op);
          }
        case SettlementRequested(
          :final requestId,
          :final creditorId,
          :final debtorId,
          :final pocket,
        ):
          if (membership.signedBy(op, creditorId) &&
              membership.at(op, debtorId) != null &&
              (created?.accountingPolicy != AccountingPolicy.satsStandardAtT0 ||
                  pocket == Pocket.sats)) {
            requests.putIfAbsent(requestId, () => op);
          }
        case final SettlementRecorded record:
          final author = membership.authorAt(op);
          if (author != null &&
              _canRecord(
                created?.accountingPolicy,
                record,
                author,
                (member) => membership.at(op, member) != null,
              )) {
            final entry = settlementKeys.putIfAbsent(
              _settlementKey(op.groupId, record),
              () => _Settlement(),
            );
            entry.declarations.add(op);
            declarations[op.opId] = (settlement: entry, declarer: author);
            applied.add(op.opId);
          }
        default:
          break;
      }
    }

    applied.addAll(requests.values.map((op) => op.opId));
    final winningRates = finalizations.map((expenseId, candidates) {
      final concurrent =
          candidates
              .where(
                (op) =>
                    !candidates.any((other) => dag.precedes(other.opId, op)),
              )
              .toList()
            ..sort((a, b) => a.opId.compareTo(b.opId));
      applied.add(concurrent.first.opId);
      return MapEntry(
        expenseId,
        (concurrent.first.payload as ExpenseRateFinalized).rateSnapshot,
      );
    });
    final voided = <OpId>{};
    final requestsByOp = {
      for (final request in requests.values)
        request.opId: (request.payload as SettlementRequested).creditorId,
    };
    bool canRemove(SignedLedgerOp op, SignedLedgerOp target) {
      if (!dag.precedes(target.opId, op)) return false;
      final author = membership.authorAt(op);
      if (author == null) return false;
      return switch (target.payload) {
        ExpenseRevision(:final payerId) =>
          expenseAuthors.containsKey(target.opId) &&
              (expenseAuthors[target.opId] == author || payerId == author),
        SettlementRecorded() => declarations[target.opId]?.declarer == author,
        SettlementRequested() => requestsByOp[target.opId] == author,
        _ => false,
      };
    }

    bool canRedact(
      SignedLedgerOp op,
      SignedLedgerOp target,
      CommitmentFieldId field,
    ) {
      if (target.payload case MemberUpserted(:final member)) {
        final author = membership.authorAt(op);
        return field == CommitmentFieldId.memberAlias &&
            applied.contains(target.opId) &&
            dag.precedes(target.opId, op) &&
            author != null &&
            (author == membership.authorAt(target) || author == member.id);
      }
      return canRemove(op, target);
    }

    bool isCounterparty(
      SignedLedgerOp op,
      OpId declarationId,
      MemberId declarer,
    ) {
      final record = _record(dag.byId[declarationId]!);
      return membership.signedBy(
        op,
        declarer == record.payerId ? record.payeeId : record.payerId,
      );
    }

    for (final op in dag.ordered) {
      switch (op.payload) {
        case SettlementConfirmed(
          :final settlementOpId,
          :final acceptedEvidenceOpId,
        ):
          final binding = declarations[settlementOpId];
          if (binding == null || !dag.precedes(settlementOpId, op)) continue;
          if (!isCounterparty(op, settlementOpId, binding.declarer)) continue;
          if (!binding.settlement.hasLiveDeclarationAt(dag, op)) continue;
          final evidenceOp = dag.byId[acceptedEvidenceOpId];
          final acceptsEvidence =
              evidenceOp != null &&
              declarations[acceptedEvidenceOpId]?.settlement ==
                  binding.settlement &&
              dag.precedes(acceptedEvidenceOpId!, op) &&
              _record(evidenceOp).evidence != null;
          binding.settlement.events.add(
            _SettlementEvent(
              op,
              settlementOpId,
              acceptsEvidence: acceptsEvidence,
            ),
          );
          applied.add(op.opId);
        case SettlementContested(:final settlementOpId):
          final binding = declarations[settlementOpId];
          if (binding != null &&
              dag.precedes(settlementOpId, op) &&
              !binding.settlement.isRemovedAt(dag, settlementOpId, op) &&
              isCounterparty(op, settlementOpId, binding.declarer)) {
            binding.settlement.events.add(_SettlementEvent(op, settlementOpId));
            applied.add(op.opId);
          }
        case SettlementWithdrawn(:final settlementOpId):
          final binding = declarations[settlementOpId];
          if (binding != null &&
              dag.precedes(settlementOpId, op) &&
              membership.signedBy(op, binding.declarer)) {
            binding.settlement.remove(settlementOpId, op);
            applied.add(op.opId);
          }
        case OpVoided(:final targetOpId):
          final target = dag.byId[targetOpId];
          if (target == null) continue;
          final lineage = lineageByRevision[targetOpId];
          if (lineage != null && targetOpId == lineage.root.opId) {
            if (!dag.precedes(targetOpId, op)) continue;
            final author = membership.authorAt(op);
            if (author == null) continue;
            // Authorize at the void's causal cut, not against a concurrent
            // edit or a later edit that could otherwise undo the deletion.
            final winner = _causalWinner(dag, lineage.liveAt(dag, op));
            if (author != expenseAuthors[targetOpId] &&
                (winner == null ||
                    (author != expenseAuthors[winner.opId] &&
                        author !=
                            (winner.payload as ExpenseRevision).payerId))) {
              continue;
            }
          } else if (!canRemove(op, target)) {
            continue;
          }
          applied.add(op.opId);
          if (lineage != null) {
            lineage.removals.putIfAbsent(targetOpId, () => []).add(op.opId);
          } else if (declarations[targetOpId] case final binding?) {
            binding.settlement.remove(targetOpId, op);
            binding.settlement.voided.add(targetOpId);
          } else {
            voided.add(targetOpId);
          }
          stripOpenings(target);
        case EvidenceRedacted(:final targetOpId, :final fieldId):
          final target = dag.byId[targetOpId];
          if (target != null &&
              target.commitments.containsKey(fieldId) &&
              canRedact(op, target, fieldId)) {
            redacted.putIfAbsent(targetOpId, () => {}).add(fieldId);
            applied.add(op.opId);
          }
        default:
          break;
      }
    }

    final lines = <Pocket, Map<MemberId, List<BalanceLine>>>{};
    final stayShares = <Pocket, Map<MemberId, BigInt>>{};
    final provisional = <SignedLedgerOp>[];
    final expenses = <ProjectedExpense>[];
    void post(
      SignedLedgerOp op,
      Pocket pocket,
      MemberId member,
      BigInt amount,
    ) {
      if (amount == BigInt.zero) return;
      lines
          .putIfAbsent(pocket, () => {})
          .putIfAbsent(member, () => [])
          .add(BalanceLine(op.opId, amount));
    }

    final policy =
        created?.accountingPolicy ?? AccountingPolicy.twoPocketFiatPreserved;
    for (final lineage in lineages.values) {
      final live = lineage.liveAt(
        dag,
        null,
        onVoided: (revision) {
          voided.add(revision.opId);
          stripOpenings(revision);
        },
      );
      final op = _causalWinner(dag, live);
      if (op == null) continue;
      final expense = op.payload as ExpenseRevision;
      final rate = winningRates[op.opId] ?? expense.t0Rate;
      expenses.add(
        ProjectedExpense._(
          rootOpId: lineage.root.opId,
          op: op,
          createdByMemberId: expenseAuthors[lineage.root.opId]!,
          lastEditedByMemberId: op == lineage.root
              ? null
              : expenseAuthors[op.opId],
          revisionCount: live.length,
          t0Rate: rate,
        ),
      );
      final convert =
          policy == AccountingPolicy.satsStandardAtT0 &&
          expense.pocket != Pocket.sats;
      if (convert && rate?.finality != RateFinality.finalized) {
        provisional.add(op);
        continue;
      }
      final pocket = convert ? Pocket.sats : expense.pocket;
      final Map<MemberId, BigInt> shares;
      try {
        shares = SplitCalculator.previewMemberAmounts(
          allocationScopeId: op.opId.toHex(),
          totalAmount: expense.amount,
          participants: expense.participants,
          expensePocket: expense.pocket,
          policy: policy,
          t0Rate: rate,
        );
      } on RangeError {
        // Cannot settle a conversion outside the wire range.
        provisional.add(op);
        continue;
      }
      final total = shares.values.fold(
        BigInt.zero,
        (sum, share) => sum + share,
      );
      final direction = _direction(expense.kind);
      for (final entry in shares.entries) {
        if (expense.kind != ExpenseKind.advance) {
          final perMember = stayShares.putIfAbsent(pocket, () => {});
          perMember.update(
            entry.key,
            (old) => old + entry.value * direction,
            ifAbsent: () => entry.value * direction,
          );
        }
        if (entry.key != expense.payerId) {
          post(op, pocket, entry.key, -entry.value * direction);
        }
      }
      post(
        op,
        pocket,
        expense.payerId,
        (total - (shares[expense.payerId] ?? BigInt.zero)) * direction,
      );
    }

    final postedByRequest = <String, BigInt>{};
    final settlements = <OpId, ProjectedSettlement>{};
    final postings = <Object, _SettlementPosting>{};
    for (final MapEntry(:key, value: binding) in settlementKeys.entries) {
      final confirmed = binding.isConfirmed(dag);
      final live = binding.declarations
          .where((alias) => confirmed || !binding.removed.contains(alias.opId))
          .toList();
      final settled = binding.result(live, confirmed: confirmed);
      if (!confirmed) voided.addAll(binding.voided);
      final declaration = settled.op;
      final record = settled.record;
      settlements[declaration.opId] = settled;
      final posting = postings[key] = _resolveSettlementPosting(
        record,
        hasLiveDeclaration: live.isNotEmpty,
        disputed: settled.contestReasonCode != null,
        causalRequestIds: [
          for (final alias in live)
            if (_record(alias).requestId case final id?)
              if (requests[id] case final request?
                  when dag.precedes(request.opId, alias))
                id,
        ],
        requests: requests,
      );
      if (!posting.posted) continue;
      for (final (member, delta) in _repaymentDeltas(record)) {
        post(declaration, record.pocket, member, delta);
      }
      if (posting.requestId case final requestId?) {
        postedByRequest.update(
          requestId,
          (paid) => paid + record.amountDischarged,
          ifAbsent: () => record.amountDischarged,
        );
      }
    }
    final openRequests = _openRequests(requests, postedByRequest, voided);
    final order = <OpId, int>{
      for (final (index, op) in dag.ordered.indexed) op.opId: index,
    };
    for (final byMember in lines.values) {
      for (final entries in byMember.values) {
        entries.sort((a, b) => order[a.opId]!.compareTo(order[b.opId]!));
      }
    }
    final tips = <OpId>{};
    final covered = <OpId>{};
    CoarseHlc? maxClock;
    for (final op in dag.ordered.reversed) {
      final admitted = applied.contains(op.opId);
      if (admitted) {
        if (!covered.contains(op.opId)) tips.add(op.opId);
        if (maxClock == null || op.hlc.compareTo(maxClock) > 0) {
          maxClock = op.hlc;
        }
      }
      if (admitted || covered.contains(op.opId)) {
        covered.addAll(op.causalParents);
      }
    }
    return GroupProjection._(
      genesis: genesis,
      appliedTips: tips,
      maxAppliedClock: maxClock,
      orderedOps: dag.ordered,
      pending: dag.pending,
      members: membership.current,
      aliasSourceOpByMember: membership.aliasSources,
      lines: lines,
      stayShares: stayShares,
      provisional: provisional,
      winningRates: winningRates,
      requests: openRequests,
      settlements: settlements,
      redactions: redacted,
      voided: voided,
      expenses: expenses,
      requestOps: requests,
      postedByRequest: postedByRequest,
      postings: postings,
    );
  }
}

final class _Dag {
  _Dag(Iterable<SignedLedgerOp> ops) {
    GroupId? groupId;
    for (final op in ops) {
      groupId ??= op.groupId;
      if (op.groupId != groupId) {
        throw ArgumentError('Expected one ledger group');
      }
      if (byId.containsKey(op.opId)) continue;
      byId[op.opId] = op;
      if (op.payload is GroupCreated) {
        if (genesis != null ||
            GroupId.hash(op.unsignedCoreBytes) != op.groupId) {
          throw const FormatException('Invalid group genesis');
        }
        genesis = op;
      }
      for (final parent in op.causalParents) {
        _children.putIfAbsent(parent, () => []).add(op);
      }
    }
    _visit((a, b) => a.hlc.compareOp(a.opId, b.hlc, b.opId), ordered.add);
    pending.addAll(byId.keys);
    pending.removeAll(ordered.map((op) => op.opId));
  }

  SignedLedgerOp? genesis;
  final byId = <OpId, SignedLedgerOp>{};
  final _children = <OpId, List<SignedLedgerOp>>{};
  final ordered = <SignedLedgerOp>[];
  final pending = <OpId>{};

  void visitBindings(
    void Function(SignedLedgerOp, MemberUpserted) consume, {
    Set<OpId> preferred = const {},
  }) {
    _visit(
      (a, b) {
        final aBinds = a.payload is MemberUpserted;
        final bBinds = b.payload is MemberUpserted;
        if (aBinds != bBinds) return aBinds ? 1 : -1;
        final aPreferred = preferred.contains(a.opId);
        final bPreferred = preferred.contains(b.opId);
        if (aPreferred != bPreferred) return aPreferred ? -1 : 1;
        return a.opId.compareTo(b.opId);
      },
      (op) {
        if (op.payload case final MemberUpserted update) consume(op, update);
      },
    );
  }

  void _visit(
    int Function(SignedLedgerOp, SignedLedgerOp) compare,
    void Function(SignedLedgerOp) emit,
  ) {
    final queue = SplayTreeSet<SignedLedgerOp>(compare);
    final remaining = {
      for (final op in byId.values) op.opId: op.causalParents.length,
    };
    queue.addAll(byId.values.where((op) => op.causalParents.isEmpty));
    while (queue.isNotEmpty) {
      final op = queue.first;
      queue.remove(op);
      emit(op);
      for (final child in _children[op.opId] ?? const <SignedLedgerOp>[]) {
        final count = remaining[child.opId]! - 1;
        remaining[child.opId] = count;
        if (count == 0) queue.add(child);
      }
    }
  }

  bool precedes(OpId ancestor, SignedLedgerOp op) {
    if (ancestor == op.opId) return false;
    final seen = <OpId>{};
    final stack = op.causalParents.toList();
    while (stack.isNotEmpty) {
      final id = stack.removeLast();
      if (id == ancestor) return true;
      if (seen.add(id)) stack.addAll(byId[id]?.causalParents ?? const []);
    }
    return false;
  }
}

/// Choose the smallest ID among the causal maxima. Unlike comparing each pair
/// by "causality then ID", this produces a consistent result for any DAG.
SignedLedgerOp? _causalWinner(_Dag dag, List<SignedLedgerOp> candidates) {
  if (candidates.length < 2) return candidates.firstOrNull;
  final ranked = candidates.toList()..sort((a, b) => a.opId.compareTo(b.opId));
  return ranked.firstWhere(
    (candidate) => !ranked.any((other) => dag.precedes(candidate.opId, other)),
  );
}

final class _ExpenseLineage {
  _ExpenseLineage(this.root);

  final SignedLedgerOp root;
  final revisions = <SignedLedgerOp>[];
  final removals = <OpId, List<OpId>>{};

  List<SignedLedgerOp> liveAt(
    _Dag dag,
    SignedLedgerOp? before, {
    void Function(SignedLedgerOp)? onVoided,
  }) {
    final removed = <OpId>{};
    final live = <SignedLedgerOp>[];
    for (final revision in revisions) {
      if (before != null && !dag.precedes(revision.opId, before)) continue;
      final parent = switch (revision.payload) {
        ExpenseUpdated(:final replacesOpId) => replacesOpId,
        _ => null,
      };
      if (removed.contains(parent) ||
          (removals[revision.opId]?.any(
                (voidId) => before == null || dag.precedes(voidId, before),
              ) ??
              false)) {
        removed.add(revision.opId);
        onVoided?.call(revision);
      } else {
        live.add(revision);
      }
    }
    return live;
  }
}

_Membership _resolveMembership(_Dag dag, GroupCreated? created) {
  final baseline = _Membership(dag, created);
  dag.visitBindings(baseline.upsert);
  final creator = baseline.creatorId;
  if (creator == null) return baseline;

  final claims = <MemberId, List<SignedLedgerOp>>{};
  for (final op in dag.ordered) {
    if (op.payload case MemberUpserted(:final member)
        when member.claimXOnlyPubkeyHex == null &&
            member.authorXOnlyPubkeyHex != null) {
      final previous = baseline.at(op, member.id);
      // A first binding must see an existing, unbound slot. The slot can
      // originate in genesis or in a later, admitted member upsert.
      if (previous == null || previous.authorXOnlyPubkeyHex != null) continue;
      final key = member.authorXOnlyPubkeyHex!;
      if (baseline.claimKeys.contains(key)) continue;
      final reservation = previous.claimXOnlyPubkeyHex;
      if (reservation == null
          ? op.authorXOnlyPubkeyHex != key
          : op.authorXOnlyPubkeyHex != reservation ||
                member.defaultWeight != previous.defaultWeight) {
        continue;
      }
      final owner = baseline.owners[key];
      if (owner != null &&
          owner != member.id &&
          baseline.history[owner]!.any(
            (entry) =>
                entry.$2.authorXOnlyPubkeyHex == key &&
                dag.precedes(entry.$1.opId, op),
          )) {
        continue;
      }
      claims.putIfAbsent(member.id, () => []).add(op);
    }
  }
  if (!claims.values.any((ops) => ops.length > 1)) return baseline;

  // A witness is a connected, signed core carrying the creator's live key
  // at its causal cut. The signature attests to its ancestors independently
  // of whether the core has an effect on balances.
  final witnesses = {
    for (final op in dag.ordered)
      if (baseline.owners[op.authorXOnlyPubkeyHex] == creator &&
          baseline.signedBy(op, creator))
        op.opId,
  };
  final initialSlots = <OpId, MemberId>{};
  final rankings = <MemberId, List<OpId>>{};
  int compareWitnesses(SignedLedgerOp a, SignedLedgerOp b) =>
      a.hlc.compareOp(a.opId, b.hlc, b.opId);
  for (final MapEntry(key: slot, value: siblings) in claims.entries) {
    if (siblings.length < 2) continue;
    final candidates = {for (final claim in siblings) claim.opId};
    final initials = <OpId>[];
    final seenClaims = <OpId, Set<OpId>>{};
    final earliest = <OpId, SignedLedgerOp>{};
    for (final op in dag.ordered) {
      // An ambiguous ancestry stays ambiguous downstream. Two claims suffice
      // to represent it, even when arbitrarily many rival cores are present.
      final seen = <OpId>{};
      for (final parent in op.causalParents) {
        seen.addAll(seenClaims[parent] ?? const {});
        if (seen.length > 1) break;
      }
      if (seen.length == 1 && witnesses.contains(op.opId)) {
        final previous = earliest[seen.single];
        if (previous == null || compareWitnesses(op, previous) < 0) {
          earliest[seen.single] = op;
        }
      }
      // A descendant of a first binding is not a competing first claim,
      // even if its branch lost in the baseline. A core cannot witness itself.
      if (seen.isEmpty && candidates.contains(op.opId)) {
        initialSlots[op.opId] = slot;
        initials.add(op.opId);
        seen.add(op.opId);
      }
      if (seen.isNotEmpty) seenClaims[op.opId] = seen;
    }
    if (initials.length > 1) {
      rankings[slot] = initials
        ..sort((a, b) {
          final aWitness = earliest[a];
          final bWitness = earliest[b];
          if (aWitness == null) return bWitness == null ? a.compareTo(b) : 1;
          if (bWitness == null) return -1;
          return compareWitnesses(aWitness, bWitness);
        });
    }
  }
  while (rankings.isNotEmpty) {
    final choices = rankings.map(
      (slot, ranked) => MapEntry(slot, ranked.first),
    );
    final preferred = choices.values.toSet();
    for (final op in dag.ordered.reversed) {
      if (preferred.contains(op.opId)) preferred.addAll(op.causalParents);
    }
    final result = _Membership(dag, created, baseline);
    dag.visitBindings((op, member) {
      final choice = choices[initialSlots[op.opId]];
      // Visiting a structural ancestor of another seat's winner does not
      // let that ancestor take a seat it lost.
      if (choice == null || choice == op.opId) result.upsert(op, member);
    }, preferred: preferred);

    var retry = false;
    for (final MapEntry(key: slot, value: choice) in choices.entries) {
      if (result.history[slot]?.any((entry) => entry.$1.opId == choice) ??
          false) {
        continue;
      }
      // A witnessed candidate still needs to pass membership validation
      // (for example, its proposed key may already belong to another slot).
      final ranked = rankings[slot]!..removeAt(0);
      if (ranked.isEmpty) rankings.remove(slot);
      retry = true;
    }
    if (!retry) return result;
  }
  return baseline;
}

/// Binding changes must be seen causally before they can authorize an action.
final class _Membership {
  _Membership(this.dag, GroupCreated? created, [this._creatorAuthority]) {
    for (final member in created?.members ?? const <LedgerMemberSpec>[]) {
      current[member.id] = member;
      history[member.id] = [(dag.genesis!, member)];
      if (member.authorXOnlyPubkeyHex case final key?) {
        owners[key] = member.id;
        if (key == dag.genesis!.authorXOnlyPubkeyHex) creatorId = member.id;
      }
      if (member.claimXOnlyPubkeyHex case final key?) claimKeys.add(key);
    }
  }
  final _Dag dag;
  final _Membership? _creatorAuthority;
  MemberId? creatorId;
  final current = <MemberId, LedgerMemberSpec>{};
  final history = <MemberId, List<(SignedLedgerOp, LedgerMemberSpec)>>{};
  // Kept out of binding history: a concurrent rename must never restore a
  // previous key or interfere with a winning claim or rotation.
  final aliases = <MemberId, List<SignedLedgerOp>>{};
  Map<MemberId, OpId> get aliasSources => {
    for (final entry in aliases.entries)
      entry.key: _causalWinner(dag, entry.value)!.opId,
  };
  // A key cannot cross slots, even after rekeying: concurrent branches may
  // still rely on its old binding. Causal checks below decide when it is live.
  final owners = <String, MemberId>{};
  final claimKeys = <String>{};

  LedgerMemberSpec? at(SignedLedgerOp op, MemberId id) {
    final records = history[id];
    if (records == null) return null;
    for (final (ancestor, member) in records.reversed) {
      if (dag.precedes(ancestor.opId, op)) return member;
    }
    return null;
  }

  bool signedBy(SignedLedgerOp op, MemberId id) =>
      at(op, id)?.authorXOnlyPubkeyHex == op.authorXOnlyPubkeyHex;

  MemberId? authorAt(SignedLedgerOp op) {
    final member = owners[op.authorXOnlyPubkeyHex];
    return member != null && signedBy(op, member) ? member : null;
  }

  void upsert(SignedLedgerOp op, MemberUpserted update) {
    final member = update.member;
    final prev = at(op, member.id);
    final priorKey = prev?.authorXOnlyPubkeyHex;
    final priorClaim = prev?.claimXOnlyPubkeyHex;
    final key = member.authorXOnlyPubkeyHex;
    final claim = member.claimXOnlyPubkeyHex;
    final hasAlias = update.aliasCommitmentHex != null;
    if (hasAlias &&
        prev != null &&
        member.defaultWeight == prev.defaultWeight &&
        key == priorKey &&
        claim == priorClaim) {
      if (authorAt(op) != null) {
        aliases.putIfAbsent(member.id, () => []).add(op);
      }
      return;
    }
    if (claim != null) return;
    if (key != null && claimKeys.contains(key)) return;
    if (_creatorAuthority case final authority?) {
      // Witnesses cannot change the creator key history that authenticated
      // them through the new ordering of claims in other slots.
      if (member.id == creatorId) {
        if (!authority.history[creatorId]!.any(
          (entry) => entry.$1.opId == op.opId,
        )) {
          return;
        }
      } else if (authority.owners[key] == creatorId) {
        return;
      }
    }
    if (prev == null) {
      if (current.containsKey(member.id)) return;
      // Bound members can add open slots; installing someone else's signing
      // key in a brand-new slot still requires the live creator's signature.
      final creator = creatorId;
      if (key == null
          ? authorAt(op) == null
          : creator == null ||
                current[creator]?.authorXOnlyPubkeyHex !=
                    op.authorXOnlyPubkeyHex ||
                !signedBy(op, creator)) {
        return;
      }
    } else {
      // Competing edits from the same causal state are ordered by op ID, not
      // by the client clock. Omitting the winner cannot reopen its old key.
      final active = current[member.id];
      if (active?.authorXOnlyPubkeyHex != priorKey ||
          active?.claimXOnlyPubkeyHex != priorClaim) {
        return;
      }
      if (priorClaim != null) {
        if (op.authorXOnlyPubkeyHex != priorClaim ||
            key == null ||
            member.defaultWeight != prev.defaultWeight) {
          return;
        }
      } else if (priorKey != null) {
        if (op.authorXOnlyPubkeyHex != priorKey || key == null) return;
      } else if (key != null) {
        if (op.authorXOnlyPubkeyHex != key) return;
      } else if (authorAt(op) == null) {
        return;
      }
    }
    if (key != null && owners.putIfAbsent(key, () => member.id) != member.id) {
      return;
    }

    current[member.id] = member;
    history.putIfAbsent(member.id, () => []).add((op, member));
    if (hasAlias) aliases.putIfAbsent(member.id, () => []).add(op);
  }
}

SettlementRecorded _record(SignedLedgerOp op) =>
    op.payload as SettlementRecorded;

bool _canRecord(
  AccountingPolicy? policy,
  SettlementRecorded record,
  MemberId? author,
  bool Function(MemberId) isMember,
) =>
    (author == record.payerId || author == record.payeeId) &&
    isMember(record.payerId) &&
    isMember(record.payeeId) &&
    (policy != AccountingPolicy.satsStandardAtT0 ||
        record.pocket == Pocket.sats);

typedef _SettlementPosting = ({bool disputed, bool posted, String? requestId});

/// Resolves the accounting outcome of an equivalence class. Declaration
/// admission and the causal cut of each request link are supplied by the caller.
_SettlementPosting _resolveSettlementPosting(
  SettlementRecorded record, {
  required bool hasLiveDeclaration,
  required bool disputed,
  required Iterable<String> causalRequestIds,
  required Map<String, SignedLedgerOp> requests,
}) {
  final posted = hasLiveDeclaration && !disputed;
  String? winner;
  if (posted) {
    for (final id in causalRequestIds) {
      final request = requests[id]?.payload as SettlementRequested?;
      if (request != null &&
          _matchesRequest(record, request) &&
          (winner == null || id.compareTo(winner) < 0)) {
        winner = id;
      }
    }
  }
  return (disputed: disputed, posted: posted, requestId: winner);
}

Map<String, OpenSettlementRequest> _openRequests(
  Map<String, SignedLedgerOp> requests,
  Map<String, BigInt> paid,
  Set<OpId> voided,
) {
  final open = <String, OpenSettlementRequest>{};
  for (final MapEntry(key: id, value: op) in requests.entries) {
    if (voided.contains(op.opId)) continue;
    final requested = (op.payload as SettlementRequested).amount;
    final remaining = requested - (paid[id] ?? BigInt.zero);
    if (remaining > BigInt.zero) {
      open[id] = OpenSettlementRequest._(op, remaining);
    }
  }
  return open;
}

List<(MemberId, BigInt)> _repaymentDeltas(SettlementRecorded record) => [
  (record.payerId, record.amountDischarged),
  (record.payeeId, -record.amountDischarged),
];

bool _matchesRequest(SettlementRecorded record, SettlementRequested request) =>
    request.creditorId == record.payeeId &&
    request.debtorId == record.payerId &&
    request.pocket == record.pocket;

Object _settlementKey(GroupId group, SettlementRecorded record) {
  final evidence = record.evidence;
  return evidence is WireLightningEvidence
      ? (
          group,
          record.pocket.currency,
          record.pocket.decimals,
          record.payerId,
          record.payeeId,
          record.amountDischarged,
          evidence.paymentHash,
        )
      : (
          record.settlementId,
          record.pocket,
          record.payerId,
          record.payeeId,
          record.amountDischarged,
        );
}

final class _SettlementEvent {
  const _SettlementEvent(
    this.op,
    this.targetId, {
    this.acceptsEvidence = false,
  });
  final SignedLedgerOp op;
  final OpId targetId;
  final bool acceptsEvidence;
}

final class _Settlement {
  final declarations = <SignedLedgerOp>[];
  final events = <_SettlementEvent>[];
  final _removals = <OpId, List<OpId>>{};
  final voided = <OpId>{};

  Iterable<OpId> get removed => _removals.keys;

  void remove(OpId declaration, SignedLedgerOp op) {
    _removals.putIfAbsent(declaration, () => []).add(op.opId);
  }

  bool isRemovedAt(_Dag dag, OpId declaration, SignedLedgerOp op) =>
      _removals[declaration]?.any((id) => dag.precedes(id, op)) ?? false;

  bool hasLiveDeclarationAt(_Dag dag, SignedLedgerOp op) => declarations.any(
    (declaration) =>
        dag.precedes(declaration.opId, op) &&
        !isRemovedAt(dag, declaration.opId, op),
  );

  // A removal changes the dispute only for confirmations that see it.
  bool isConfirmed(_Dag dag) {
    final contested = <OpId>{};
    for (final event in events) {
      if (event.op.payload is SettlementContested) {
        contested.add(event.targetId);
      }
      if (event.op.payload is SettlementConfirmed &&
          (event.acceptsEvidence ||
              contested.every((id) => isRemovedAt(dag, id, event.op)))) {
        return true;
      }
    }
    return false;
  }

  ProjectedSettlement result(
    List<SignedLedgerOp> live, {
    required bool confirmed,
  }) {
    // Keep a representative of a completely removed class for its history,
    // but do not use removed aliases to choose the live evidence or dispute.
    final ranked = (live.isEmpty ? declarations.toList() : live.toList())
      ..sort((a, b) => a.opId.compareTo(b.opId));
    final first = ranked.first;
    final original = _record(first).evidence;
    var evidence = original;
    var evidenceSourceOpId = original == null ? null : first.opId;
    if (original is WireLightningEvidence && !original.hasMatchingPreimage) {
      for (final alias in ranked.skip(1)) {
        final supplied = _record(alias).evidence;
        if (supplied is WireLightningEvidence && supplied.hasMatchingPreimage) {
          evidence = WireLightningEvidence(
            paymentHash: original.paymentHash,
            preimage: supplied.preimage,
            amountMsat: original.amountMsat,
            payeePubkeyHex: original.payeePubkeyHex,
          );
          evidenceSourceOpId = alias.opId;
          break;
        }
      }
    }
    String? contest;
    if (!confirmed) {
      for (final event in events) {
        if (event.op.payload case SettlementContested(:final reasonCode)
            when !_removals.containsKey(event.targetId)) {
          contest = reasonCode;
          break;
        }
      }
    }
    return ProjectedSettlement._(
      op: first,
      evidence: evidence,
      evidenceSourceOpId: evidenceSourceOpId,
      verificationStatus: confirmed
          ? VerificationStatus.payeeConfirmed
          : contest != null
          ? VerificationStatus.contested
          : evidence?.verificationStatus ?? VerificationStatus.none,
      isPosted: live.isNotEmpty && contest == null,
      contestReasonCode: contest,
    );
  }
}

PocketBalances _freezeBalances(PocketBalances balances) => Map.unmodifiable(
  balances.map(
    (pocket, values) =>
        MapEntry(pocket, Map<MemberId, BigInt>.unmodifiable(values)),
  ),
);

BigInt _direction(ExpenseKind kind) =>
    kind == ExpenseKind.refund ? -BigInt.one : BigInt.one;

bool _matchesRate(Pocket pocket, RateSnapshot rate) =>
    rate.forexLeg.pair == 'USD/${pocket.currency.code}';

bool _withinFinalizationWindow(ExpenseRevision expense, RateSnapshot rate) {
  final delta =
      CoarseHlc.utcMinute(rate.observedAtUtc) - expense.occurredAtUtcMinute;
  const day = 24 * 60;
  return delta >= -14 * day && delta <= 365 * day;
}

BigInt? _analyticsSats(ExpenseRevision expense, RateSnapshot? rate) {
  if (rate == null ||
      !_matchesRate(expense.pocket, rate) ||
      rate.finality != RateFinality.finalized) {
    return null;
  }
  try {
    final sats = rate.fiatMinorToSatsExact(
      expense.amount,
      fiatDecimals: expense.pocket.decimals,
    );
    return sats * _direction(expense.kind);
  } on RangeError {
    return null;
  }
}

/// Each transfer component must balance and needs at least one fewer edge
/// than members. Maximize the number of balanced components, then settle
/// each with at most that many edges. Use greedy for bounded runtime.
List<SuggestedTransfer> _minimumTransfers(
  Pocket pocket,
  Map<MemberId, BigInt> balances,
) {
  final entries = balances.entries.toList()
    ..sort((a, b) => a.key.compareTo(b.key));
  final debtors = [
    for (final entry in entries)
      if (entry.value.isNegative) (entry.key, -entry.value),
  ];
  final creditors = [
    for (final entry in entries)
      if (entry.value > BigInt.zero) (entry.key, entry.value),
  ];
  if (debtors.isEmpty || creditors.isEmpty) return const [];
  List<SuggestedTransfer> fallback() =>
      List.unmodifiable(_greedyTransfers(pocket, debtors, creditors));
  if (debtors.length > 8 || creditors.length > 8) return fallback();

  List<BigInt> subsetSums(List<(MemberId, BigInt)> side) {
    final sums = List.filled(1 << side.length, BigInt.zero);
    for (var mask = 1; mask < sums.length; mask++) {
      final bit = mask & -mask;
      sums[mask] = sums[mask ^ bit] + side[bit.bitLength - 1].$2;
    }
    return sums;
  }

  final debtSums = subsetSums(debtors);
  final creditSums = subsetSums(creditors);
  final creditMasks = <BigInt, List<int>>{};
  for (var mask = 1; mask < creditSums.length; mask++) {
    creditMasks.putIfAbsent(creditSums[mask], () => []).add(mask);
  }
  final population = List.filled(1 << 8, 0);
  for (var mask = 1; mask < population.length; mask++) {
    population[mask] = population[mask >> 1] + (mask & 1);
  }

  const maxVisitedStates = 4096;
  var visited = 0;
  final memo = <int, ({int groups, int debts, int credits})>{};
  int stateKey(int d, int c) => (d << 8) | c;
  int? partition(int d, int c) {
    if (++visited >= maxVisitedStates) return null;
    final key = stateKey(d, c);
    if (memo[key] case final cached?) return cached.groups;
    final upper = min(population[d], population[c]);
    var best = (groups: 1, debts: d, credits: c);
    if (upper > 1) {
      // Anchor the first component to one debtor so we do not enumerate
      // the same partition in several component orders.
      final anchor = d & -d;
      final optional = d ^ anchor;
      search:
      for (
        var part = (optional - 1) & optional;
        ;
        part = (part - 1) & optional
      ) {
        final mask = part | anchor;
        final remainingDebts = d ^ mask;
        if (population[remainingDebts] >= best.groups) {
          for (final matching in creditMasks[debtSums[mask]] ?? const <int>[]) {
            if ((matching & c) != matching) continue;
            final remainingCredits = c ^ matching;
            if (population[remainingCredits] < best.groups) continue;
            final rest = partition(remainingDebts, remainingCredits);
            if (rest == null) return null;
            if (rest + 1 > best.groups) {
              best = (groups: rest + 1, debts: mask, credits: matching);
              if (best.groups == upper) break search;
            }
          }
        }
        if (part == 0) break;
      }
    }
    memo[key] = best;
    return best.groups;
  }

  var d = debtSums.length - 1;
  var c = creditSums.length - 1;
  if (partition(d, c) == null) return fallback();
  final result = <SuggestedTransfer>[];
  while (d != 0) {
    final component = memo[stateKey(d, c)]!;
    result.addAll(
      _greedyTransfers(
        pocket,
        [
          for (var i = 0; i < debtors.length; i++)
            if ((component.debts & (1 << i)) != 0) debtors[i],
        ],
        [
          for (var i = 0; i < creditors.length; i++)
            if ((component.credits & (1 << i)) != 0) creditors[i],
        ],
      ),
    );
    d ^= component.debts;
    c ^= component.credits;
  }
  return List.unmodifiable(result);
}

List<SuggestedTransfer> _greedyTransfers(
  Pocket pocket,
  List<(MemberId, BigInt)> debtors,
  List<(MemberId, BigInt)> creditors,
) {
  // Both sides are in ascending member ID order; retain the first maximum
  // to break ties even after a partial payment changes the amounts.
  int largest(List<BigInt> side) {
    var winner = 0;
    for (var i = 1; i < side.length; i++) {
      if (side[i] > side[winner]) winner = i;
    }
    return winner;
  }

  final debts = [for (final entry in debtors) entry.$2];
  final credits = [for (final entry in creditors) entry.$2];
  final result = <SuggestedTransfer>[];
  while (true) {
    final d = largest(debts);
    final c = largest(credits);
    final amount = debts[d] < credits[c] ? debts[d] : credits[c];
    if (amount == BigInt.zero) return result;
    result.add(
      SuggestedTransfer(
        debtorId: debtors[d].$1,
        creditorId: creditors[c].$1,
        pocket: pocket,
        amount: amount,
      ),
    );
    debts[d] -= amount;
    credits[c] -= amount;
  }
}
