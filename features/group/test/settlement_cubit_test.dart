import 'dart:async';
import 'dart:typed_data';

import 'package:group/group.dart';
import 'package:kit/kit.dart';
import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';
import 'package:sync/sync.dart';
import 'package:test/test.dart';

class _FailingReferenceStore extends SecretsStore {
  final _delegate = InMemorySecretsStore();
  int referenceAttempts = 0;

  @override
  bool get isPersistent => false;

  @override
  Future<Uint8List?> read(String key) => _delegate.read(key);

  @override
  Future<void> write(String key, Uint8List value) async {
    if (key.contains('/ref/')) {
      referenceAttempts++;
      throw StateError('Reference storage unavailable');
    }
    await _delegate.write(key, value);
  }

  @override
  Future<bool> writeIfAbsent(String key, Uint8List value) =>
      _delegate.writeIfAbsent(key, value);

  @override
  Future<void> delete(String key) => _delegate.delete(key);

  @override
  void close() => _delegate.close();
}

final class _PausedRepaymentPreparation extends _FailingReferenceStore {
  final entered = Completer<void>();
  final release = Completer<void>();
  bool pause = false;

  @override
  Future<Uint8List?> read(String key) async {
    if (pause && key.endsWith('/me') && !entered.isCompleted) {
      entered.complete();
      await release.future;
    }
    return super.read(key);
  }
}

void main() {
  for (final action in ['confirm', 'contest', 'withdraw']) {
    test('a peer merge under the writer lock makes $action stale', () async {
      Completer<void>? mergeEntered;
      Completer<void>? originRecorded;
      final release = Completer<void>();
      final local = _openWorkspace(
        syncStore: SyncStore.memory(
          persist: (_) async {
            if (originRecorded case final done? when !done.isCompleted) {
              done.complete();
            }
          },
        ),
        ledger: MemoryLedgerStore(
          persist: (_) async {
            if (mergeEntered case final done? when !done.isCompleted) {
              done.complete();
              await release.future;
            }
          },
        ),
      );
      final peer = _openWorkspace();
      final group = await _newGroup(local);
      final transfer = await _owe(local, group, Pocket.sats, BigInt.from(500));
      await peer.join((await local.inviteLink(group)).fragment);
      await peer.claim(group, transfer.debtorId);
      Future<void> sync(GroupWorkspace source, GroupWorkspace target) async =>
          target.ledger.merge(
            (await source.ledger.readOps(group)).map((row) => row.entry),
          );
      await sync(local, peer);
      await sync(peer, local);
      final author = action == 'withdraw' ? local : peer;
      final declaration = await author.append(
        group,
        SettlementRecorded(
          settlementId: 'a' * 32,
          payerId: transfer.debtorId,
          payeeId: transfer.creditorId,
          pocket: Pocket.sats,
          amountDischarged: BigInt.from(100),
        ),
      );
      await sync(author, identical(author, local) ? peer : local);
      final snapshot = (await local.project(group))
          .settlements[declaration.opId]!;
      final remote = await peer.append(
        group,
        action == 'withdraw'
            ? SettlementConfirmed(settlementOpId: declaration.opId)
            : SettlementWithdrawn(settlementOpId: declaration.opId),
      );
      final cubit = SettlementCubit(local, group);
      addTearDown(cubit.close);
      mergeEntered = Completer<void>();
      final merge = sync(peer, local);
      await mergeEntered.future;
      originRecorded = Completer<void>();
      final writing = switch (action) {
        'confirm' => cubit.confirm(snapshot),
        'contest' => cubit.contest(snapshot),
        _ => cubit.withdraw(snapshot),
      };
      final rejected = expectLater(
        writing,
        throwsA(isA<SettlementRequestChanged>()),
      );
      try {
        await originRecorded.future.timeout(const Duration(seconds: 3));
      } finally {
        release.complete();
      }
      await merge;
      await rejected;
      final events = (await local.ledger.readOps(group))
          .map((row) => row.op)
          .where(
            (op) =>
                op.payload is SettlementConfirmed ||
                op.payload is SettlementContested ||
                op.payload is SettlementWithdrawn,
          );
      expect(events.map((op) => op.opId), [remote.opId]);
    });
  }

  test(
    'a dispute confirmation names the alias supplying the displayed proof',
    () async {
      final receiver = _openWorkspace();
      final payer = _openWorkspace();
      final group = await _newGroup(receiver);
      final transfer = await _owe(
        receiver,
        group,
        Pocket.sats,
        BigInt.from(500),
      );
      await payer.join((await receiver.inviteLink(group)).fragment);
      await payer.claim(group, transfer.debtorId);
      await payer.ledger.merge(
        (await receiver.ledger.readOps(group)).map((row) => row.entry),
      );
      const hash =
          '66687aadf862bd776c8fc18b8e9f8e20089714856ee233b3902a591d0d5f2925';
      Future<SignedLedgerOp> declare(int n, int amount, {bool proof = false}) =>
          payer.append(
            group,
            SettlementRecorded(
              settlementId: n.toRadixString(16).padLeft(32, '0'),
              payerId: transfer.debtorId,
              payeeId: transfer.creditorId,
              pocket: Pocket.sats,
              amountDischarged: BigInt.from(amount),
              evidence: WireLightningEvidence(
                paymentHash: hash,
                preimage: proof ? '0' * 64 : null,
              ),
            ),
          );
      (SignedLedgerOp, SignedLedgerOp)? chosen;
      for (var n = 1; n <= 30 && chosen == null; n++) {
        final hashOnly = await declare(2 * n, n);
        final withProof = await declare(2 * n + 1, n, proof: true);
        if (hashOnly.opId.compareTo(withProof.opId) < 0) {
          chosen = (hashOnly, withProof);
        }
      }
      final (canonical, source) = chosen!;
      await receiver.ledger.merge(
        (await payer.ledger.readOps(group)).map((row) => row.entry),
      );
      final snapshot = await receiver.project(group);
      final item = snapshot.settlements[canonical.opId]!;
      expect(
        (item.evidence as WireLightningEvidence).hasMatchingPreimage,
        isTrue,
      );
      await receiver.append(
        group,
        SettlementContested(
          settlementOpId: canonical.opId,
          reasonCode: 'disputed',
        ),
      );
      final cubit = SettlementCubit(receiver, group);
      addTearDown(cubit.close);
      await cubit.confirm(
        (await receiver.project(group)).settlements[canonical.opId]!,
      );
      final resolved = await receiver.project(group);
      final confirmation = resolved.orderedOps
          .map((op) => op.payload)
          .whereType<SettlementConfirmed>()
          .single;
      expect(confirmation.acceptedEvidenceOpId, source.opId);
      expect(resolved.settlements[canonical.opId]!.isPosted, isTrue);
      expect(
        resolved.netBalancesByPocket[Pocket.sats],
        snapshot.netBalancesByPocket[Pocket.sats],
      );
    },
  );
  test(
    'closing waits for accepted repayment preparation and writes once',
    () async {
      final secrets = _PausedRepaymentPreparation();
      final workspace = GroupWorkspace(
        ledger: MemoryLedgerStore(),
        secrets: secrets,
        keys: BagatelleKeyManager(secrets),
        syncStore: SyncStore.memory(),
        historicalQuote: (_, _) async => null,
        spotQuote: (_) async => null,
        inviteBase: Uri.https('bagatelle.app'),
      );
      final group = await _newGroup(workspace);
      final amount = BigInt.from(500);
      final transfer = await _owe(workspace, group, Pocket.sats, amount);
      final first = SettlementCubit(workspace, group);
      final late = SettlementCubit(workspace, group);
      addTearDown(() async {
        await first.close();
        await late.close();
        await workspace.ledger.close();
        await workspace.syncStore.close();
        secrets.close();
      });
      secrets.pause = true;
      final recording = first.record(transfer, amount, null, pending: true);
      await secrets.entered.future;
      var disposed = false;
      final closing = workspace.dispose().then((_) => disposed = true);
      try {
        await Future<void>.delayed(Duration.zero);
        expect(disposed, isFalse);
        expect(
          await late.record(transfer, amount, null, pending: true),
          isFalse,
        );
      } finally {
        secrets.release.complete();
        await closing;
        await recording;
      }
      expect(await recording, isTrue);
      expect((await workspace.ledger.project(group)).settlements, hasLength(1));
    },
  );

  test('a signed peer merge holding the journal writer wins over a queued repayment', () async {
    Completer<void>? mergeEntered;
    Completer<void>? originRecorded;
    final mergeRelease = Completer<void>();
    final workspace = _openWorkspace(
      syncStore: SyncStore.memory(
        persist: (_) async {
          if (originRecorded case final recorded? when !recorded.isCompleted) {
            recorded.complete();
          }
        },
      ),
      ledger: MemoryLedgerStore(
        persist: (_) async {
          if (mergeEntered case final entered? when !entered.isCompleted) {
            entered.complete();
            await mergeRelease.future;
          }
        },
      ),
    );
    final peer = _openWorkspace();
    final group = await _newGroup(workspace);
    final original = await _owe(
      workspace,
      group,
      Pocket.sats,
      BigInt.from(500),
    );
    await peer.join((await workspace.inviteLink(group)).fragment);
    await peer.claim(group, original.debtorId);
    await peer.ledger.merge(
      (await workspace.ledger.readOps(group)).map((row) => row.entry),
    );
    final remote = await peer.append(
      group,
      SettlementRecorded(
        settlementId: 'f' * 32,
        payerId: original.debtorId,
        payeeId: original.creditorId,
        pocket: original.pocket,
        amountDischarged: BigInt.from(100),
      ),
    );
    final cubit = SettlementCubit(workspace, group);
    addTearDown(cubit.close);
    expect(
      await cubit.record(original, BigInt.from(450), null, pending: true),
      isTrue,
    );
    mergeEntered = Completer<void>();
    final merge = workspace.ledger.merge(
      (await peer.ledger.readOps(group)).map((row) => row.entry),
    );
    await mergeEntered.future;
    originRecorded = Completer<void>();
    final flush = workspace.pendingRepayment.flush();
    try {
      await originRecorded.future.timeout(const Duration(seconds: 3));
    } finally {
      mergeRelease.complete();
    }
    await merge;
    expect(await flush, isFalse);
    final pending = workspace.pendingRepayment.active!;
    expect(pending.writeError, isA<SettlementDebtChanged>());
    expect(pending.record.amountDischarged, BigInt.from(450));
    expect((await workspace.project(group)).settlements.keys, [remote.opId]);
  });

  test('two signed peers count fiat debt paid in sats once through confirm, dispute, resolution and withdrawal', () async {
    final rate = demoRate(Currency.eur, DateTime.utc(2026), spot: true);
    final creditor = _openWorkspace();
    final debtor = _openWorkspace(quote: rate);
    final group = await _newGroup(creditor);
    final pocket = Pocket.fiat(Currency.eur);
    final original = await _owe(creditor, group, pocket, BigInt.from(7950));
    final receiver = SettlementCubit(creditor, group);
    addTearDown(receiver.close);
    final requestId = await receiver.request(original);
    await debtor.join((await creditor.inviteLink(group)).fragment);
    await debtor.claim(group, original.debtorId);

    Future<void> sync(GroupWorkspace source, GroupWorkspace destination) async {
      final rows = await source.ledger.readOps(group);
      await destination.ledger.merge(rows.map((row) => row.entry));
    }

    Future<ProjectedSettlement> declare(int value, {bool proof = true}) async {
      await sync(creditor, debtor);
      final current = debtor
          .transfers(await debtor.project(group), pocket)
          .single;
      final cubit = SettlementCubit(debtor, group);
      addTearDown(cubit.close);
      await cubit.convert(true, pocket);
      final amount = BigInt.from(value);
      expect(
        await cubit.record(
          current,
          amount,
          proof
              ? KitEvidenceInput(
                  kind: KitEvidenceKind.lightning,
                  text:
                      '66687aadf862bd776c8fc18b8e9f8e20089714856ee233b3902a591d0d5f2925 ${'0' * 64}',
                  shareTxid: false,
                )
              : null,
          pending: true,
        ),
        isTrue,
      );
      expect(await debtor.pendingRepayment.flush(), isTrue);
      await sync(debtor, creditor);
      final item = (await creditor.project(group)).settlements.values
          .singleWhere((item) => item.record.amountDischarged == amount);
      expect(item.record.pocket, pocket);
      expect(item.record.requestId, requestId);
      expect(
        item.record.paidSats,
        rate.fiatMinorToSatsExact(amount, fiatDecimals: 2),
      );
      expect(item.record.settlementRate?.btcToFiat, rate.btcToFiat);
      if (proof) {
        expect(item.verificationStatus, VerificationStatus.preimageVerified);
      }
      return item;
    }

    Future<GroupProjection> checkDebt(int amount) async {
      await sync(creditor, debtor);
      final view = await creditor.project(group);
      for (final projection in [view, await debtor.project(group)]) {
        expect(
          projection.netBalancesByPocket[pocket]?[original.creditorId],
          BigInt.from(amount),
        );
        expect(
          projection.netBalancesByPocket[pocket]?[original.debtorId],
          BigInt.from(-amount),
        );
        expect(projection.netBalancesByPocket[Pocket.sats], isNull);
        expect(
          projection.openSettlementRequests[requestId]?.remainingAmount,
          BigInt.from(amount),
        );
      }
      return view;
    }

    final first = await declare(2000);
    final alias = first.record;
    await debtor.append(
      group,
      SettlementRecorded(
        settlementId: 'e' * 32,
        payerId: alias.payerId,
        payeeId: alias.payeeId,
        pocket: alias.pocket,
        amountDischarged: alias.amountDischarged,
        paidSats: alias.paidSats,
        settlementRate: alias.settlementRate,
        evidence: alias.evidence,
        requestId: alias.requestId,
      ),
    );
    await sync(debtor, creditor);
    var view = await checkDebt(5950);
    final canonical = view.settlements.values.single;
    await receiver.confirm(canonical);
    await expectLater(
      receiver.confirm(canonical),
      throwsA(isA<SettlementRequestChanged>()),
    );
    view = await checkDebt(5950);
    expect(
      view.settlements.values.single.verificationStatus,
      VerificationStatus.payeeConfirmed,
    );

    final second = await declare(1000);
    await checkDebt(4950);
    await receiver.contest(second);
    await expectLater(
      receiver.contest(second),
      throwsA(isA<SettlementRequestChanged>()),
    );
    view = await checkDebt(5950);
    final contested = view.settlements[second.op.opId]!;
    expect(contested.verificationStatus, VerificationStatus.contested);
    expect(contested.isPosted, isFalse);
    await receiver.confirm(contested);
    await expectLater(
      receiver.confirm(contested),
      throwsA(isA<SettlementRequestChanged>()),
    );
    view = await checkDebt(4950);
    expect(
      view.settlements[second.op.opId]!.verificationStatus,
      VerificationStatus.payeeConfirmed,
    );

    final third = await declare(500, proof: false);
    await checkDebt(4450);
    await receiver.contest(third);
    view = await checkDebt(4950);
    final sender = SettlementCubit(debtor, group);
    addTearDown(sender.close);
    final disputedThird = view.settlements[third.op.opId]!;
    await sender.withdraw(disputedThird);
    await expectLater(
      sender.withdraw(disputedThird),
      throwsA(isA<SettlementRequestChanged>()),
    );
    await sync(debtor, creditor);
    view = await checkDebt(4950);
    expect(view.settlements[third.op.opId]!.isPosted, isFalse);
    expect(view.settlements[third.op.opId]!.contestReasonCode, isNull);
  });

  test('a pending draft blocks requests only for its directional pair, pocket and group', () async {
    final workspace = _openWorkspace();
    final a = await _newGroup(workspace);
    final b = await _newGroup(workspace);
    final nadia = await workspace.addOpenMember(a, 'Nadia');
    final eur = Pocket.fiat(Currency.eur);
    final original = await _owe(workspace, a, eur, BigInt.from(7950));
    final inSats = await _owe(workspace, a, Pocket.sats, BigInt.from(2300));
    final anotherGroup = await _owe(workspace, b, eur, BigInt.from(1500));
    await workspace.append(
      a,
      ExpenseAdded(
        kind: ExpenseKind.expense,
        pocket: eur,
        amount: BigInt.from(1100),
        payerId: original.creditorId,
        participants: [ExpenseShareSpec(memberId: nadia)],
        occurredAtUtcMinute: workspace.nowMinute,
      ),
    );
    final form = SettlementCubit(workspace, a);
    final otherGroup = SettlementCubit(workspace, b);
    addTearDown(form.close);
    addTearDown(otherGroup.close);
    expect(
      await form.record(original, BigInt.from(2000), null, pending: true),
      isTrue,
    );
    final projection = await workspace.project(a);
    final offers = workspace.offeredTransfers(a, projection, eur);
    final partial = offers.singleWhere(
      (item) => item.debtorId == original.debtorId,
    );
    await expectLater(
      form.request(partial),
      throwsA(isA<PendingRepaymentBlocksRequest>()),
    );
    await form.request(offers.singleWhere((item) => item.debtorId == nadia));
    await form.request(inSats);
    await otherGroup.request(anotherGroup);
    expect((await workspace.project(a)).openSettlementRequests, hasLength(2));
    expect((await workspace.project(b)).openSettlementRequests, hasLength(1));
    expect(await workspace.pendingRepayment.flush(), isTrue);
    final id = await form.request(partial);
    final posted = await workspace.project(a);
    expect(posted.settlements.values.single.record.requestId, isNull);
    expect(
      posted.openSettlementRequests[id]!.remainingAmount,
      BigInt.from(5950),
    );
  });

  test('offers match the real projection after each partial repayment without changing posted debt', () async {
    final workspace = _openWorkspace();
    final group = await _newGroup(workspace);
    final pocket = Pocket.fiat(Currency.eur);
    final first = SettlementCubit(workspace, group);
    final second = SettlementCubit(workspace, group);
    addTearDown(first.close);
    addTearDown(second.close);
    final original = await _owe(workspace, group, pocket, BigInt.from(7950));
    expect(
      await first.record(original, BigInt.from(2000), null, pending: true),
      isTrue,
    );
    final posted = await workspace.project(group);
    expect(
      workspace.transfers(posted, pocket).single.amount,
      BigInt.from(7950),
    );
    final reduced = workspace.offeredTransfers(group, posted, pocket).single;
    expect(reduced.amount, BigInt.from(5950));
    expect(
      await second.record(reduced, BigInt.from(1000), null, pending: true),
      isTrue,
    );
    final once = await workspace.project(group);
    expect(once.settlements, hasLength(1));
    expect(workspace.transfers(once, pocket).single.amount, reduced.amount);
    expect(
      workspace.offeredTransfers(group, once, pocket).single.amount,
      BigInt.from(4950),
    );
    expect(await workspace.pendingRepayment.flush(), isTrue);
    final twice = await workspace.project(group);
    expect(twice.settlements, hasLength(2));
    expect(
      workspace.offeredTransfers(group, twice, pocket).single.amount,
      BigInt.from(4950),
    );
  });

  for (final pocket in [Pocket.fiat(Currency.eur), Pocket.sats]) {
    test(
      '$pocket unsigned repayment survives changed debt and requires new consent',
      () async {
        final workspace = _openWorkspace();
        final peer = _openWorkspace();
        final group = await _newGroup(workspace);
        final original = await _owe(
          workspace,
          group,
          pocket,
          BigInt.from(7950),
        );
        await peer.join((await workspace.inviteLink(group)).fragment);
        await peer.claim(group, original.debtorId);
        await peer.ledger.merge(
          (await workspace.ledger.readOps(group)).map((row) => row.entry),
        );
        final cubit = SettlementCubit(workspace, group);
        addTearDown(cubit.close);
        final entered = BigInt.from(6000);
        expect(
          await cubit.record(original, entered, null, pending: true),
          isTrue,
        );
        final draft = workspace.pendingRepayment.active!;
        expect((await workspace.project(group)).settlements, isEmpty);
        await peer.append(
          group,
          SettlementRecorded(
            settlementId: 'd' * 32,
            payerId: original.debtorId,
            payeeId: original.creditorId,
            pocket: pocket,
            amountDischarged: BigInt.from(2000),
          ),
        );
        await workspace.ledger.merge(
          (await peer.ledger.readOps(group)).map((row) => row.entry),
        );
        expect(await workspace.pendingRepayment.flush(), isFalse);
        expect(draft.status, PendingRepaymentStatus.needsReview);
        expect(draft.writeError, isA<SettlementDebtChanged>());
        expect(draft.record.amountDischarged, entered);
        expect(workspace.pendingRepayment.active, same(draft));
        final projection = await workspace.project(group);
        expect(projection.settlements, hasLength(1));
        final fresh = workspace.transfers(projection, pocket).single;
        expect(fresh.amount, BigInt.from(5950));
        final review = SettlementCubit(
          workspace,
          group,
          replacing: draft,
          expectation: SettlementExpectation(
            transfer: fresh,
            owed: fresh.amount,
            request: null,
          ),
        );
        addTearDown(review.close);
        expect(review.state.needsDebtConsent, isTrue);
        expect(
          await review.record(
            fresh,
            entered,
            null,
            pending: true,
            replacing: draft,
          ),
          isFalse,
        );
        review.setOverpaymentConfirmed(true);
        expect(
          await review.record(
            fresh,
            entered,
            null,
            pending: true,
            replacing: draft,
          ),
          isFalse,
          reason: 'Overpayment approval alone does not renew the debt consent.',
        );
        review.confirmUpdatedDebt();
        expect(
          await review.record(
            fresh,
            entered,
            null,
            pending: true,
            replacing: draft,
          ),
          isTrue,
        );
        final first = workspace.pendingRepayment.flush();
        expect(workspace.pendingRepayment.flush(), same(first));
        expect(await first, isTrue);
        expect(
          (await workspace.project(group)).settlements.values
              .map((item) => item.record.amountDischarged),
          unorderedEquals([BigInt.from(2000), entered]),
        );
      },
    );
  }

  test('second recording flushes the original group; only explicit undo drops the new draft', () async {
    final workspace = _openWorkspace();
    final a = await _newGroup(workspace);
    final b = await _newGroup(workspace);
    final first = SettlementCubit(workspace, a);
    final second = SettlementCubit(workspace, b);
    addTearDown(first.close);
    addTearDown(second.close);
    final amount = BigInt.from(2000);
    final t1 = await _owe(workspace, a, Pocket.sats, amount);
    final t2 = await _owe(workspace, b, Pocket.sats, amount);
    expect(await first.record(t1, amount, null, pending: true), isTrue);
    expect(await second.record(t2, amount, null, pending: true), isTrue);
    expect((await workspace.project(a)).settlements, hasLength(1));
    expect((await workspace.project(b)).settlements, isEmpty);
    final draft = workspace.pendingRepayment.active!;
    expect(draft.group, b);
    expect(workspace.pendingRepayment.undo(draft), isTrue);
    expect(await workspace.pendingRepayment.flush(), isTrue);
    expect((await workspace.project(b)).settlements, isEmpty);
  });

  test(
    'a different signed payload with the draft ID is not repayment recovery',
    () async {
      final workspace = _openWorkspace();
      final group = await _newGroup(workspace);
      final amount = BigInt.from(2000);
      final transfer = await _owe(workspace, group, Pocket.sats, amount);
      final cubit = SettlementCubit(workspace, group);
      addTearDown(cubit.close);
      expect(await cubit.record(transfer, amount, null, pending: true), isTrue);
      final draft = workspace.pendingRepayment.active!;
      final other = await workspace.append(
        group,
        SettlementRecorded(
          settlementId: draft.record.settlementId,
          payerId: draft.record.payerId,
          payeeId: draft.record.payeeId,
          pocket: draft.record.pocket,
          amountDischarged: amount ~/ BigInt.two,
        ),
      );
      expect(await workspace.pendingRepayment.flush(), isFalse);
      expect(draft.status, PendingRepaymentStatus.needsReview);
      expect((await workspace.project(group)).settlements.keys, [other.opId]);
    },
  );

  test('replacing an unsigned repayment adds non-Lightning proof to its only declaration', () async {
    var fail = false;
    final workspace = _openWorkspace(
      ledger: MemoryLedgerStore(
        persist: (_) async {
          if (fail) throw StateError('Disk unavailable');
        },
      ),
    );
    final group = await _newGroup(workspace);
    final amount = BigInt.from(2000);
    final transfer = await _owe(workspace, group, Pocket.sats, amount);
    final cubit = SettlementCubit(workspace, group);
    addTearDown(cubit.close);
    expect(await cubit.record(transfer, amount, null, pending: true), isTrue);
    final draft = workspace.pendingRepayment.active!;
    fail = true;
    expect(await workspace.pendingRepayment.flush(), isFalse);
    expect(draft.status, PendingRepaymentStatus.failed);
    expect((await workspace.project(group)).settlements, isEmpty);
    fail = false;
    final review = SettlementCubit(workspace, group, replacing: draft);
    addTearDown(review.close);
    expect(
      await review.record(
        transfer,
        amount,
        const KitEvidenceInput(
          kind: KitEvidenceKind.externalReference,
          text: 'Synthetic receipt',
        ),
        pending: true,
        replacing: draft,
      ),
      isTrue,
    );
    expect(
      workspace.pendingRepayment.active!.record.settlementId,
      draft.record.settlementId,
    );
    expect(await workspace.pendingRepayment.flush(), isTrue);
    final signed =
        (await workspace.ledger.readOps(group))
                .where((row) => row.op.payload is SettlementRecorded)
                .single
                .op
                .payload
            as SettlementRecorded;
    expect(signed.evidence, isA<CommittedRefEvidence>());
    expect((await workspace.project(group)).settlements, hasLength(1));
  });

  test(
    'a write failure keeps the unsigned draft and retry writes once',
    () async {
      var failure = false;
      final workspace = _openWorkspace(
        ledger: MemoryLedgerStore(
          persist: (_) async {
            if (failure) throw StateError('Disk unavailable');
          },
        ),
      );
      final group = await _newGroup(workspace);
      final amount = BigInt.from(2000);
      final t = await _owe(workspace, group, Pocket.sats, amount);
      final cubit = SettlementCubit(workspace, group);
      addTearDown(cubit.close);
      expect(await cubit.record(t, amount, null, pending: true), isTrue);
      final draft = workspace.pendingRepayment.active!;
      failure = true;
      expect(await workspace.pendingRepayment.flush(), isFalse);
      expect(draft.status, PendingRepaymentStatus.failed);
      expect((await workspace.project(group)).settlements, isEmpty);
      failure = false;
      final review = SettlementCubit(workspace, group, replacing: draft);
      addTearDown(review.close);
      expect(
        await review.record(t, amount, null, pending: true, replacing: draft),
        isTrue,
      );
      expect(await workspace.pendingRepayment.flush(), isTrue);
      expect((await workspace.project(group)).settlements, hasLength(1));
    },
  );

  test(
    'a remote balance drop invalidates consent to a smaller excess',
    () async {
      GroupWorkspace openWorkspace() {
        final secrets = InMemorySecretsStore();
        final workspace = GroupWorkspace(
          ledger: MemoryLedgerStore(),
          secrets: secrets,
          keys: BagatelleKeyManager(secrets),
          syncStore: SyncStore.memory(),
          historicalQuote: (_, _) async => null,
          spotQuote: (_) async => null,
          inviteBase: Uri.https('bagatelle.app'),
        );
        addTearDown(() async {
          await workspace.dispose();
          await workspace.ledger.close();
          await workspace.syncStore.close();
          secrets.close();
        });
        return workspace;
      }

      final workspace = openWorkspace();
      final peer = openWorkspace();
      final group = await workspace.create(
        title: 'Concurrent settlement',
        members: [(name: 'Alice', weight: 1), (name: 'Bob', weight: 1)],
        currency: Currency.eur,
        policy: AccountingPolicy.twoPocketFiatPreserved,
      );
      final pocket = Pocket.fiat(Currency.eur);
      final transfer = await _owe(workspace, group, pocket, BigInt.from(100));
      final invite = await workspace.inviteLink(group);
      await peer.join(invite.fragment);
      await peer.claim(group, transfer.debtorId);
      await peer.ledger.merge(
        (await workspace.ledger.readOps(group)).map((row) => row.entry),
      );
      final cubit = SettlementCubit(workspace, group);
      addTearDown(cubit.close);
      final entered = BigInt.from(120);
      cubit.setOverpaymentConfirmed(true);

      await peer.append(
        group,
        SettlementRecorded(
          settlementId: 'a' * 32,
          payerId: transfer.debtorId,
          payeeId: transfer.creditorId,
          pocket: pocket,
          amountDischarged: BigInt.from(60),
        ),
      );
      await workspace.ledger.merge(
        (await peer.ledger.readOps(group)).map((row) => row.entry),
      );
      expect(
        workspace
            .transfers(await workspace.project(group), pocket)
            .single
            .amount,
        BigInt.from(40),
      );

      expect(await cubit.record(transfer, entered, null), isFalse);
      expect(cubit.state.suggestedAmount, BigInt.from(40));
      expect(cubit.state.overpaymentConfirmed, isFalse);
      expect((await workspace.project(group)).settlements, hasLength(1));
      expect(await cubit.record(transfer, entered, null), isFalse);
      cubit.setOverpaymentConfirmed(true);
      expect(await cubit.record(transfer, entered, null), isTrue);
      expect((await workspace.project(group)).settlements, hasLength(2));
    },
  );

  for (final available in [true, false]) {
    test(
      'repayment must resolve the spot quote again (available=$available)',
      () async {
        final when = DateTime.utc(2026);
        final initial = demoRate(Currency.eur, when, spot: true);
        final updated = demoRate(
          Currency.eur,
          when.add(const Duration(hours: 1)),
          spot: false,
        );
        RateSnapshot? spot = initial;
        final workspace = _openWorkspace(
          resolveSpot: (_) async => spot,
          clock: () => when,
        );
        final group = await _newGroup(workspace);
        final cubit = SettlementCubit(workspace, group);
        addTearDown(cubit.close);
        final pocket = Pocket.fiat(Currency.eur);
        final amount = BigInt.from(1000);
        final transfer = await _owe(workspace, group, pocket, amount);
        await cubit.convert(true, pocket);
        spot = available ? updated : null;
        expect(await cubit.record(transfer, amount, null), isFalse);
        expect((await workspace.project(group)).settlements, isEmpty);
        expect(cubit.state.status, isNotNull);
        if (available) {
          expect(cubit.state.rate, updated);
          final before = initial.fiatMinorToSatsExact(amount, fiatDecimals: 2);
          final after = updated.fiatMinorToSatsExact(amount, fiatDecimals: 2);
          expect(cubit.state.changedSats, (old: before, updated: after));
          expect(
            cubit.state.status!.replaceAll('\u202f', ''),
            contains('$after sats au lieu de $before'),
          );
          expect(await cubit.record(transfer, amount, null), isTrue);
          final record = (await workspace.project(group))
              .settlements
              .values
              .single
              .record;
          expect(
            record.paidSats,
            updated.fiatMinorToSatsExact(amount, fiatDecimals: 2),
          );
        }
      },
    );
  }

  test('record keeps the Bitcoin mode selected at submission', () async {
    final secrets = InMemorySecretsStore();
    final rate = demoRate(Currency.eur, DateTime.utc(2026), spot: true);
    final workspace = GroupWorkspace(
      ledger: MemoryLedgerStore(),
      secrets: secrets,
      keys: BagatelleKeyManager(secrets),
      syncStore: SyncStore.memory(),
      historicalQuote: (_, _) async => null,
      spotQuote: (_) async => rate,
      clock: () => rate.observedAtUtc,
      inviteBase: Uri.https('bagatelle.app'),
    );
    addTearDown(() async {
      await workspace.dispose();
      await workspace.ledger.close();
      await workspace.syncStore.close();
      secrets.close();
    });
    final group = await workspace.create(
      title: 'Test',
      members: [(name: 'Alix', weight: 1), (name: 'Dom', weight: 1)],
      currency: Currency.eur,
      policy: AccountingPolicy.twoPocketFiatPreserved,
    );
    final cubit = SettlementCubit(workspace, group);
    addTearDown(cubit.close);
    final pocket = Pocket.fiat(Currency.eur);
    final amount = BigInt.from(100);
    final transfer = await _owe(workspace, group, pocket, amount);
    await cubit.convert(true, pocket);
    final saving = cubit.record(transfer, amount, null);
    await cubit.convert(false, pocket);
    expect(await saving, isTrue);
    final record = (await workspace.ledger.project(group))
        .settlements
        .values
        .single
        .record;
    expect(record.settlementRate?.btcToFiat, rate.btcToFiat);
    expect(record.paidSats, rate.fiatMinorToSatsExact(amount, fiatDecimals: 2));
  });

  test(
    'private-reference write failure does not repost a settlement',
    () async {
      final secrets = _FailingReferenceStore();
      final workspace = GroupWorkspace(
        ledger: MemoryLedgerStore(),
        secrets: secrets,
        keys: BagatelleKeyManager(secrets),
        syncStore: SyncStore.memory(),
        historicalQuote: (_, _) async => null,
        spotQuote: (_) async => null,
        inviteBase: Uri.https('bagatelle.app'),
      );
      addTearDown(() async {
        await workspace.dispose();
        await workspace.ledger.close();
        await workspace.syncStore.close();
        secrets.close();
      });
      final group = await workspace.create(
        title: 'Test',
        members: [(name: 'Alix', weight: 1), (name: 'Dom', weight: 1)],
        currency: Currency.eur,
        policy: AccountingPolicy.twoPocketFiatPreserved,
      );
      final cubit = SettlementCubit(workspace, group);
      addTearDown(cubit.close);
      final amount = BigInt.from(100);
      final transfer = await _owe(workspace, group, Pocket.sats, amount);
      final reference = KitEvidenceInput(
        kind: KitEvidenceKind.onChainReference,
        text: 'a' * 64,
        shareTxid: false,
      );
      final first = await cubit.record(transfer, amount, reference);
      expect((await workspace.ledger.project(group)).settlements, hasLength(1));
      final repeated = await cubit.record(transfer, amount, reference);
      expect((await workspace.ledger.project(group)).settlements, hasLength(1));
      expect(secrets.referenceAttempts, 2);
      expect(first, isTrue);
      expect(repeated, isFalse);
      expect(cubit.state.busy, isFalse);
      expect(cubit.state.recorded, isTrue);
      expect(cubit.state.warning, contains('référence privée'));
    },
  );
}

GroupWorkspace _openWorkspace({
  MemoryLedgerStore? ledger,
  RateSnapshot? quote,
  SyncStore? syncStore,
  SpotQuote? resolveSpot,
  DateTime Function()? clock,
}) {
  final secrets = InMemorySecretsStore();
  final workspace = GroupWorkspace(
    ledger: ledger ?? MemoryLedgerStore(),
    secrets: secrets,
    keys: BagatelleKeyManager(secrets),
    syncStore: syncStore ?? SyncStore.memory(),
    historicalQuote: (_, _) async => null,
    spotQuote: resolveSpot ?? (_) async => quote,
    clock: clock ?? (quote == null ? null : () => quote.observedAtUtc),
    inviteBase: Uri.https('bagatelle.app'),
  );
  addTearDown(() async {
    await workspace.dispose();
    await workspace.ledger.close();
    await workspace.syncStore.close();
    secrets.close();
  });
  return workspace;
}

Future<GroupId> _newGroup(GroupWorkspace workspace) => workspace.create(
  title: 'Test',
  members: [(name: 'Alice', weight: 1), (name: 'Bob', weight: 1)],
  currency: Currency.eur,
  policy: AccountingPolicy.twoPocketFiatPreserved,
);

Future<SuggestedTransfer> _owe(
  GroupWorkspace workspace,
  GroupId group,
  Pocket pocket,
  BigInt amount,
) async {
  await workspace.append(
    group,
    ExpenseAdded(
      kind: ExpenseKind.expense,
      pocket: pocket,
      amount: amount,
      payerId: MemberId('m0'),
      participants: [ExpenseShareSpec(memberId: MemberId('m1'))],
      occurredAtUtcMinute: workspace.nowMinute,
    ),
  );
  return workspace.transfers(await workspace.project(group), pocket).single;
}
