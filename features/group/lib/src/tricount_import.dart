import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:sync/sync.dart';
import 'package:tricount/tricount.dart';

enum TricountImportFailure { limits, invalidRows, cancelled, failed, unknown }

final class TricountImportException implements Exception {
  const TricountImportException(this.reason);
  final TricountImportFailure reason;
  @override
  String toString() => 'TricountImportException(${reason.name})';
}

final class TricountImportCancellation {
  final _cancelled = Completer<void>();
  Future<void> get stopped => _cancelled.future;

  void cancel() {
    if (!_cancelled.isCompleted) _cancelled.complete();
  }

  void check() {
    if (_cancelled.isCompleted) {
      throw const TricountImportException(TricountImportFailure.cancelled);
    }
  }
}

typedef TricountPlannedRow = ({
  ExpenseKind kind,
  MemberId payer,
  BigInt amount,
  Map<MemberId, BigInt> shares,
  ExpenseCategory category,
  int minute,
  String? label,
});

// Reserve approximately 36 manifest references for subsequent ordinary
// expenses and rate-finalisation operations. Initial imports start compacted.
const _manifestHeadroomBytes = 4096;
const _importManifestBudget =
    EnvelopeCodec.maxBodyBytes - _manifestHeadroomBytes;
const _estimatedChunkCapacity = EnvelopeCodec.maxBodyBytes - 4096;
const _estimatedReferenceBytes = 112;

List<EncodedChunkBody> tricountPublicationChunks(
  Iterable<LedgerOpEntry> entries,
) => LedgerWireCodec.splitChunks(LedgerWireCodec.orderedSnapshot(entries));

/// Use the source order, not the importer's seat order, so the labels shown
/// before choosing an identity match the charter for every choice.
Map<String, String> tricountDisplayNames(TricountPreview preview) {
  final names = preview.members.map((id, member) => MapEntry(id, member.name));
  final occupied = names.values.toSet();
  final seen = <String>{};
  int bytes(String name) => utf8.encode(jsonEncode(name)).length;
  var remaining = max(
    0,
    768 - utf8.encode(jsonEncode([preview.title, ...names.values])).length,
  );
  return names.map((id, name) {
    if (seen.add(name)) return MapEntry(id, name);
    final budget = bytes(name) + remaining;
    for (var ordinal = 2; ; ordinal++) {
      final suffix = ' $ordinal';
      final prefix = StringBuffer();
      for (final rune in name.runes) {
        final next = String.fromCharCode(rune);
        final trial = '$prefix$next$suffix';
        if (utf8.encode(trial).length > 256 || bytes(trial) > budget) break;
        prefix.write(next);
      }
      final candidate = prefix.isEmpty
          ? (ordinal - 2).toRadixString(36)
          : '${prefix.toString().trimRight()}$suffix';
      if (bytes(candidate) > budget && preview.members.length <= 16) continue;
      if (!occupied.add(candidate)) continue;
      remaining += bytes(name) - bytes(candidate);
      return MapEntry(id, candidate);
    }
  });
}

/// Source IDs, capabilities and the registry identifier are not in the plan.
final class TricountCreationPlan {
  TricountCreationPlan._(
    this.title,
    this.currency,
    this.charter,
    this.rows,
    this.balances,
    this.adjustedLabels,
  );

  factory TricountCreationPlan.fromPreview(
    TricountPreview preview,
    String chosenMember,
  ) {
    if (preview.members.length > 16 || preview.rows.length > 10000) _limits();
    if (!preview.members.containsKey(chosenMember)) _invalid();
    final order = [
      chosenMember,
      ...preview.members.keys.where((id) => id != chosenMember),
    ];
    final ids = {
      for (final (index, id) in order.indexed) id: MemberId('m$index'),
    };
    final displayNames = tricountDisplayNames(preview);
    final charter = [
      for (final id in order)
        MemberCharterEntry(id: ids[id]!, localDisplayName: displayNames[id]),
    ]..sort((a, b) => a.id.compareTo(b.id));
    if (utf8
            .encode(
              jsonEncode([
                preview.title,
                ...charter.map((member) => member.localDisplayName),
              ]),
            )
            .length >
        768) {
      _limits();
    }
    final rows = <TricountPlannedRow>[];
    final balances = {for (final id in ids.values) id: BigInt.zero};
    var adjustedLabels = 0;
    var estimatedBytes = 4096; // genesis and small variable wire overhead
    for (final row in preview.rows) {
      final payer = ids[row.payerId];
      if (payer == null || row.amount <= BigInt.zero || row.shares.isEmpty) {
        _invalid();
      }
      if (row.shares.keys.any((id) => !ids.containsKey(id)) ||
          row.shares.values.any((value) => value.isNegative) ||
          row.shares.values.fold(BigInt.zero, (a, b) => a + b) != row.amount) {
        _invalid();
      }
      final shares = {
        for (final share in row.shares.entries) ids[share.key]!: share.value,
      };
      final kind = switch (row.kind) {
        TricountRowKind.expense => ExpenseKind.expense,
        TricountRowKind.transfer => ExpenseKind.advance,
        TricountRowKind.income => ExpenseKind.refund,
      };
      if (kind == ExpenseKind.advance &&
          (shares.length != 1 || shares.containsKey(payer))) {
        _invalid();
      }
      final multiplier = kind == ExpenseKind.refund ? -BigInt.one : BigInt.one;
      balances[payer] = balances[payer]! + multiplier * row.amount;
      for (final share in shares.entries) {
        balances[share.key] = balances[share.key]! - multiplier * share.value;
      }
      final date = row.date.calendarDay;
      final occurred =
          row.date.instantUtc ?? DateTime(date.year, date.month, date.day, 12);
      final allowed = FieldOpening.isAllowedValue(row.title);
      if (row.labelAdjusted || !allowed) adjustedLabels++;
      // Bound expensive signing up front. Estimate the encoded core/signature,
      // per-share member/amount fields, and the escaped detachable opening.
      estimatedBytes += 1100 + 82 * shares.length;
      if (allowed && row.title.isNotEmpty) {
        estimatedBytes += utf8.encode(jsonEncode(row.title)).length + 82;
      }
      if (estimatedBytes >
          (_importManifestBudget ~/ _estimatedReferenceBytes) *
              _estimatedChunkCapacity) {
        _limits();
      }
      rows.add((
        kind: kind,
        payer: payer,
        amount: row.amount,
        shares: Map.unmodifiable(shares),
        category: ExpenseCategory.values.byName(row.category.name),
        minute: CoarseHlc.utcMinute(occurred),
        label: allowed && row.title.isNotEmpty ? row.title : null,
      ));
    }
    if (preview.balances.length != balances.length ||
        balances.values.fold(BigInt.zero, (a, b) => a + b) != BigInt.zero ||
        ids.entries.any(
          (entry) => balances[entry.value] != preview.balances[entry.key],
        )) {
      _invalid();
    }
    return TricountCreationPlan._(
      preview.title,
      preview.currency,
      List.unmodifiable(charter),
      List.unmodifiable(rows),
      Map.unmodifiable(balances),
      adjustedLabels,
    );
  }

  final String title;
  final Currency currency;
  final List<MemberCharterEntry> charter;
  final List<TricountPlannedRow> rows;
  final Map<MemberId, BigInt> balances;
  final int adjustedLabels;
}

Never _limits() =>
    throw const TricountImportException(TricountImportFailure.limits);
Never _invalid() =>
    throw const TricountImportException(TricountImportFailure.invalidRows);

typedef _Identity = ({Uint8List secret, String publicKey});
final _random = Random.secure();
Uint8List _randomBytes(int size) =>
    Uint8List.fromList(List.generate(size, (_) => _random.nextInt(256)));

_Identity _identity() {
  for (var i = 0; i < 16; i++) {
    final secret = _randomBytes(32);
    try {
      return (
        secret: secret,
        publicKey: encodeLowerHex(
          const Secp256k1Adapter().deriveXOnlyPubkey(secret),
        ),
      );
    } on ArgumentError {
      secret.fillRange(0, secret.length, 0);
    }
  }
  _invalid();
}

final class TricountBatch {
  TricountBatch(
    this.group,
    this.authorKey,
    this.groupKey,
    this.claimKeys,
    this.entries,
    this.adjustedLabels,
  );
  final LocalLedgerGroup group;
  final Uint8List authorKey;
  final Uint8List groupKey;
  final Map<MemberId, Uint8List> claimKeys;
  final List<LedgerOpEntry> entries;
  final int adjustedLabels;

  void clear() {
    for (final key in [authorKey, groupKey, ...claimKeys.values]) {
      key.fillRange(0, key.length, 0);
    }
  }
}

typedef TricountSigningInput = ({
  GroupId group,
  List<OpId> parents,
  CoarseHlc clock,
  Uint8List secret,
  ExpenseAdded expense,
});

SignedLedgerOp signTricountExpense(TricountSigningInput input) =>
    LedgerOpCodec.sign(
      groupId: input.group,
      causalParents: input.parents,
      hlc: input.clock,
      secretKey32: input.secret,
      payload: input.expense,
    );

/// A single chain plus redundant genesis parents is available only for the
/// comparison benchmark.
Future<TricountBatch> buildTricountBatch(
  TricountCreationPlan plan,
  int now,
  Uri base,
  List<Uri> relays, {
  bool benchmarkLinear = false,
  TricountImportCancellation? cancellation,
  Future<SignedLedgerOp> Function(TricountSigningInput)? signOnWorker,
}) async {
  final me = MemberId('m0');
  final author = _identity();
  final secret = _randomBytes(32);
  final claims = <MemberId, _Identity>{};
  var complete = false;
  try {
    for (final member in plan.charter) {
      if (member.id != me) claims[member.id] = _identity();
    }
    var hlc = CoarseHlc(now, 0);
    final genesis = LedgerOpCodec.sign(
      hlc: hlc,
      secretKey32: author.secret,
      payload: GroupCreated(
        genesisNonce16: encodeLowerHex(_randomBytes(16)),
        accountingPolicy: AccountingPolicy.twoPocketFiatPreserved,
        defaultFiatCurrency: plan.currency,
        members: [
          for (final member in plan.charter)
            LedgerMemberSpec(
              id: member.id,
              defaultWeight: member.defaultWeight,
              authorXOnlyPubkeyHex: member.id == me ? author.publicKey : null,
              claimXOnlyPubkeyHex: claims[member.id]?.publicKey,
            ),
        ],
        hlc: hlc,
      ),
    );
    final group = genesis.groupId;
    try {
      for (final MemberId? target
          in claims.isEmpty ? <MemberId?>[null] : claims.keys) {
        if (cancellation != null) {
          await Future<void>.delayed(Duration.zero);
          cancellation.check();
        }
        final invite = GroupInvite(
          groupSecret32: secret,
          groupTitle: plan.title,
          members: plan.charter,
          genesis: genesis,
          relays: relays,
          targetMemberId: target,
          slotClaimSecret32: claims[target]?.secret,
        );
        try {
          final fragment = InviteFragmentCodec.encode(invite);
          final link = base.replace(fragment: fragment.substring(1));
          final decoded = InviteFragmentCodec.decode(link.fragment);
          try {
            if (decoded.groupId != group || decoded.targetMemberId != target) {
              _limits();
            }
          } finally {
            final claim = decoded.takeSlotClaimSecret32();
            claim?.fillRange(0, claim.length, 0);
          }
        } finally {
          final claim = invite.takeSlotClaimSecret32();
          claim?.fillRange(0, claim.length, 0);
        }
      }
    } on FormatException {
      _limits();
    }
    final entries = [LedgerOpEntry(genesis)];
    final pocket = Pocket.fiat(plan.currency);
    final tips = List.filled(benchmarkLinear ? 1 : 8, genesis.opId);
    final width = signOnWorker == null || benchmarkLinear ? 1 : 2;
    // Neighbouring rows occupy independent lanes. Assign clocks in source
    // order and advance each tip only after both signed results return.
    for (var start = 0; start < plan.rows.length; start += width) {
      cancellation?.check();
      final inputs = <(int, TricountSigningInput, FieldOpening?)>[];
      for (
        var index = start;
        index < min(start + width, plan.rows.length);
        index++
      ) {
        final row = plan.rows[index];
        final slot = index % tips.length;
        final parents = [
          tips[slot],
          if (benchmarkLinear && index != 0) genesis.opId,
        ];
        final label = row.label;
        final opening = label == null
            ? null
            : FieldOpening.fresh(
                fieldId: CommitmentFieldId.label,
                value: label,
              );
        hlc = hlc.tick(now);
        inputs.add((
          slot,
          (
            group: group,
            parents: parents,
            clock: hlc,
            secret: author.secret,
            expense: ExpenseAdded(
              kind: row.kind,
              pocket: pocket,
              amount: row.amount,
              payerId: row.payer,
              participants: [
                for (final share in row.shares.entries)
                  ExpenseShareSpec(
                    memberId: share.key,
                    exactShareOverride: share.value,
                  ),
              ],
              occurredAtUtcMinute: row.minute,
              category: row.category,
              labelCommitmentHex: opening == null
                  ? null
                  : await CommitmentManager.computeCommitmentHex(opening),
            ),
          ),
          opening,
        ));
      }
      final signed = signOnWorker == null
          ? [for (final (_, input, _) in inputs) signTricountExpense(input)]
          : await Future.wait([
              for (final (_, input, _) in inputs) signOnWorker(input),
            ]);
      cancellation?.check();
      for (final (index, (slot, _, opening)) in inputs.indexed) {
        final op = signed[index];
        tips[slot] = op.opId;
        entries.add(
          LedgerOpEntry(op, openings: {CommitmentFieldId.label: ?opening}),
        );
      }
    }
    await verifyTricountBatch(plan, entries);
    try {
      final chunks = tricountPublicationChunks(entries);
      final manifest = SyncManifest(
        groupId: group,
        chunks: [
          for (final (index, chunk) in chunks.indexed)
            ChunkRef(
              chunkDTag: 'chunk:${index.toRadixString(16).padLeft(32, '0')}',
              fullEnvelopeSha256Hex: '0' * 64,
              opIdsCount: chunk.opIdsCount,
            ),
        ],
      );
      if (manifest.encode().length > _importManifestBudget) _limits();
    } on FormatException {
      _limits();
    }
    final batch = TricountBatch(
      LocalLedgerGroup(
        groupId: group,
        localTitle: plan.title,
        charterJson: jsonEncode({
          'members': [
            for (final member in plan.charter)
              [member.id.value, member.defaultWeight, member.localDisplayName],
          ],
        }),
        localPrivateRefsJson: '{}',
        createdAtUtcMinute: now,
      ),
      author.secret,
      secret,
      claims.map((id, key) => MapEntry(id, key.secret)),
      entries,
      plan.adjustedLabels,
    );
    complete = true;
    return batch;
  } finally {
    if (!complete) {
      for (final key in [
        author.secret,
        secret,
        ...claims.values.map((key) => key.secret),
      ]) {
        key.fillRange(0, key.length, 0);
      }
    }
  }
}

Future<void> verifyTricountBatch(
  TricountCreationPlan plan,
  List<LedgerOpEntry> entries,
) async {
  if (entries.length != plan.rows.length + 1) _invalid();
  final genesis = entries.first.op;
  final me = MemberId('m0');
  final pocket = Pocket.fiat(plan.currency);
  final projected = GroupProjector.project(entries.map((entry) => entry.op));
  final admitted = {
    for (final expense in projected.expenses) expense.rootOpId: expense,
  };
  if (projected.genesis?.opId != genesis.opId ||
      projected.pendingMissingParentOpIds.isNotEmpty ||
      admitted.length != plan.rows.length) {
    _invalid();
  }
  for (final (index, row) in plan.rows.indexed) {
    final entry = entries[index + 1];
    final expense = admitted[entry.op.opId];
    if (expense == null ||
        expense.createdByMemberId != me ||
        entry.op.authorXOnlyPubkeyHex != genesis.authorXOnlyPubkeyHex) {
      _invalid();
    }
    final payload = expense.expense;
    if (payload.kind != row.kind ||
        payload.payerId != row.payer ||
        payload.amount != row.amount ||
        payload.pocket != pocket ||
        payload.occurredAtUtcMinute != row.minute ||
        payload.category != row.category ||
        payload.participants.length != row.shares.length ||
        payload.participants.any(
          (share) => row.shares[share.memberId] != share.exactShareOverride,
        )) {
      _invalid();
    }
    final verified = await CommitmentManager.verifyAndFilterOpenings(
      entry.op,
      entry.openings,
    );
    if (verified[CommitmentFieldId.label]?.value != row.label) _invalid();
  }
  final balances = projected.netBalancesByPocket[pocket] ?? {};
  if (plan.balances.entries.any(
    (entry) => (balances[entry.key] ?? BigInt.zero) != entry.value,
  )) {
    _invalid();
  }
}
