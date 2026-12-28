import 'dart:async';
import 'dart:typed_data';

import 'package:group/group.dart';
import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';
import 'package:sync/sync.dart';
import 'package:test/test.dart';

// Public BOLT #11 coffee receipt (CC BY 4.0, lightning/bolts #11 examples).
const _invoice =
    'lnbc2500u1pvjluezsp5zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zygs'
    'pp5qqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqypqdq5xysxxatsyp3k7e'
    'nxv4jsxqzpu9qrsgquk0rl77nj30yxdy8j9vdx85fkpmdla2087ne0xh8nhedh8w27kyke0l'
    'p53ut353s06fv3qfegext0eh0ymjpf39tuven09sam30g4vgpfna3rh';

final class _PausedSyncSecrets extends SecretsStore {
  final _store = InMemorySecretsStore();
  final started = Completer<void>();
  final resume = Completer<void>();

  @override
  bool get isPersistent => false;

  @override
  Future<Uint8List?> read(String key) async {
    if (key.startsWith('outer.v1/')) {
      if (!started.isCompleted) started.complete();
      await resume.future;
    }
    return _store.read(key);
  }

  @override
  Future<void> write(String key, Uint8List value) => _store.write(key, value);

  @override
  Future<bool> writeIfAbsent(String key, Uint8List value) =>
      _store.writeIfAbsent(key, value);

  @override
  Future<void> delete(String key) => _store.delete(key);

  @override
  void close() => _store.close();
}

GroupWorkspace _peer(SecretsStore secrets) => GroupWorkspace(
  ledger: MemoryLedgerStore(),
  secrets: secrets,
  keys: BagatelleKeyManager(secrets),
  syncStore: SyncStore.memory(),
  historicalQuote: (_, _) async => null,
  spotQuote: (_) async => null,
  inviteBase: Uri.https('bagatelle.app'),
);

Future<void> _closePeer(GroupWorkspace peer) async {
  await peer.dispose();
  await peer.ledger.close();
  await peer.syncStore.close();
  peer.secrets.close();
}

void main() {
  late GroupWorkspace workspace;
  late GroupId group;
  late ExpensesCubit cubit;
  late HistoricalQuote historicalQuote;
  Future<void> Function()? beforeAppend;

  setUp(() async {
    historicalQuote = (_, _) async => null;
    beforeAppend = null;
    final secrets = InMemorySecretsStore();
    workspace = GroupWorkspace(
      ledger: MemoryLedgerStore(),
      secrets: secrets,
      keys: BagatelleKeyManager(secrets),
      syncStore: SyncStore.memory(persist: (_) async => beforeAppend?.call()),
      historicalQuote: (currency, minute) => historicalQuote(currency, minute),
      spotQuote: (_) async => null,
      inviteBase: Uri.https('bagatelle.app'),
    );
    group = await workspace.create(
      title: 'Test',
      members: [
        (name: 'Alix', weight: 1),
        (name: 'Dom', weight: 2),
        (name: 'Bao', weight: 1),
      ],
      currency: Currency.eur,
      policy: AccountingPolicy.twoPocketFiatPreserved,
      reserveSlots: true,
    );
    cubit = ExpensesCubit(
      workspace,
      group,
      fiat: Currency.eur,
      pocket: Pocket.fiat(Currency.eur),
      payer: MemberId('m0'),
      members: (await workspace.ledger.project(group)).members,
    );
  });

  tearDown(() async {
    if (!cubit.isClosed) await cubit.close();
    await workspace.dispose();
    await workspace.ledger.close();
    await workspace.syncStore.close();
    workspace.secrets.close();
  });

  test('local entries do not parent or tick from rejected DAG tips', () async {
    final root = (await workspace.ledger.project(group)).genesis!;
    final bill = ExpenseAdded(
      kind: ExpenseKind.expense,
      pocket: Pocket.sats,
      amount: BigInt.one,
      payerId: MemberId('m0'),
      participants: [ExpenseShareSpec(memberId: MemberId('m1'))],
      occurredAtUtcMinute: workspace.nowMinute,
    );
    final outsider = Uint8List(32)..[31] = 29;
    final rejected = LedgerOpCodec.sign(
      groupId: group,
      causalParents: [root.opId],
      hlc: CoarseHlc(workspace.nowMinute + 100, 0),
      secretKey32: outsider,
      payload: bill,
    );
    outsider.fillRange(0, outsider.length, 0);
    await workspace.ledger.append(rejected);
    final saved = await workspace.append(group, bill);
    expect(saved.causalParents, [root.opId]);
    expect(
      saved.hlc.physicalUtcMinute,
      lessThan(rejected.hlc.physicalUtcMinute),
    );
    expect(
      (await workspace.ledger.readOps(group)).map((row) => row.op.opId),
      contains(rejected.opId),
    );
  });

  test(
    'reserved claim signer cannot record a transfer before rotation',
    () async {
      final slot = MemberId('m1');
      final link = await workspace.inviteLink(group, targetMemberId: slot);
      final invite = InviteFragmentCodec.decode(link.fragment);
      final claim = invite.takeSlotClaimSecret32()!;
      try {
        final transfer = LedgerOpCodec.sign(
          groupId: group,
          causalParents: [invite.genesis.opId],
          hlc: CoarseHlc(workspace.nowMinute, 1),
          secretKey32: claim,
          payload: SettlementRecorded(
            settlementId: 'c' * 32,
            payerId: slot,
            payeeId: MemberId('m0'),
            pocket: Pocket.sats,
            amountDischarged: BigInt.one,
          ),
        );
        await workspace.ledger.append(transfer);
        expect((await workspace.ledger.project(group)).settlements, isEmpty);
      } finally {
        claim.fillRange(0, claim.length, 0);
      }
    },
  );

  test(
    'creator discards the stored reservation after observing a claim',
    () async {
      final slot = MemberId('m1');
      final key = 'workspace.v1/${group.toHex()}/slotClaim/${slot.value}';
      final stored = await workspace.secrets.read(key);
      expect(stored != null, isTrue);
      stored?.fillRange(0, stored.length, 0);
      final joiner = _peer(InMemorySecretsStore());
      addTearDown(() => _closePeer(joiner));
      final invitation = await workspace.inviteLink(
        group,
        targetMemberId: slot,
      );
      await joiner.join(invitation.fragment);
      final rows = await joiner.ledger.readOps(group);
      await workspace.ledger.merge(rows.map((row) => row.entry));
      await workspace.synchronize(group);
      final remainder = await workspace.secrets.read(key);
      remainder?.fillRange(0, remainder.length, 0);
      expect(remainder == null, isTrue);
      expect(await workspace.inviteTargets(group), isNot(contains(slot)));
      await expectLater(
        workspace.inviteLink(group, targetMemberId: slot),
        throwsStateError,
      );
    },
  );

  test('advance excludes the payer without resetting the expense split', () {
    cubit.setDigits('12');
    cubit.setWeight(MemberId('m1'), 3);
    final split = cubit.state.weights;
    cubit.setKind(ExpenseKind.advance);
    expect(cubit.shares!.single.memberId, MemberId('m1'));
    cubit.setPayer(MemberId('m1'));
    expect(cubit.shares!.single.memberId, MemberId('m0'));
    cubit.setKind(ExpenseKind.expense);
    expect(cubit.state.weights, split);
  });

  test('exact split drafts keep EUR and satoshi amounts separate', () {
    final alice = MemberId('m0');
    final bob = MemberId('m1');
    cubit.setWeight(MemberId('m2'), 0);
    cubit.setMode(SplitMode.exactAmounts);
    cubit.setDigits('100,00');
    cubit.setExact(alice, '60,00');
    cubit.setExact(bob, '40,00');

    cubit.togglePocket();
    expect(cubit.state.pocket, Pocket.sats);
    expect(cubit.state.exact, isEmpty);
    cubit.setDigits('1000');
    cubit.setExact(alice, '800');
    cubit.setExact(bob, '200');

    cubit.togglePocket();
    expect(cubit.state.digits, '100,00');
    expect(cubit.exactAmounts, {
      alice: BigInt.from(6000),
      bob: BigInt.from(4000),
    });
    cubit.togglePocket();
    expect(cubit.state.digits, '1000');
    expect(cubit.exactAmounts, {
      alice: BigInt.from(800),
      bob: BigInt.from(200),
    });
  });

  test(
    'exact shares in the inactive pocket make an otherwise empty draft dirty',
    () {
      expect(cubit.hasDraftChanges, isFalse);
      cubit.togglePocket();
      cubit.setExact(MemberId('m1'), '12');
      cubit.togglePocket();
      expect(cubit.state.digits, isEmpty);
      expect(cubit.state.exact, isEmpty);
      expect(cubit.hasDraftChanges, isTrue);
    },
  );

  test(
    'cancelling split after pasting a Lightning invoice restores the expense',
    () async {
      cubit.setDigits('100,00');
      cubit.setMode(SplitMode.exactAmounts);
      cubit.setExact(MemberId('m0'), '60,00');
      cubit.setExact(MemberId('m1'), '40,00');
      final before = cubit.state;
      cubit.openSplit();
      await cubit.pasteInvoice(_invoice);
      expect(cubit.state.pocket, Pocket.sats);
      expect(cubit.state.evidence is WireLightningEvidence, isTrue);
      expect(cubit.state.time, isNot(before.time));
      cubit.setMode(SplitMode.equal);
      cubit.closeSplit(false);
      expect(cubit.state.pocket, before.pocket);
      expect(cubit.state.digits, before.digits);
      expect(cubit.state.time, before.time);
      expect(cubit.state.evidence, before.evidence);
      expect(cubit.state.mode, before.mode);
      expect(cubit.state.exact, before.exact);
    },
  );

  test('a merged signed edit wins between signing and append', () async {
    cubit.setDigits('20,00');
    final original = (await cubit.save('Train'))!;
    final peer = _peer(InMemorySecretsStore());
    addTearDown(() => _closePeer(peer));
    final bob = MemberId('m1');
    await peer.join(
      (await workspace.inviteLink(group, targetMemberId: bob)).fragment,
    );
    await peer.claim(group, bob);
    await peer.ledger.merge(
      (await workspace.ledger.readOps(group)).map((row) => row.entry),
    );
    await workspace.ledger.merge(
      (await peer.ledger.readOps(group)).map((row) => row.entry),
    );

    final projection = await workspace.project(group);
    final editor = ExpensesCubit(
      workspace,
      group,
      fiat: Currency.eur,
      pocket: Pocket.fiat(Currency.eur),
      payer: MemberId('m0'),
      members: projection.members,
      projection: projection,
      editing: projection.expenses.single,
    );
    addTearDown(editor.close);
    editor.setDigits('25,00');
    final remote = await peer.append(
      group,
      ExpenseUpdated(
        targetExpenseOpId: original.opId,
        replacesOpId: original.opId,
        kind: ExpenseKind.expense,
        pocket: Pocket.fiat(Currency.eur),
        amount: BigInt.from(3000),
        payerId: MemberId('m0'),
        participants: [ExpenseShareSpec(memberId: bob)],
        occurredAtUtcMinute: workspace.nowMinute,
      ),
    );
    beforeAppend = () async {
      beforeAppend = null;
      await workspace.ledger.merge([LedgerOpEntry(remote)]);
    };
    expect(await editor.save('Local encore ouvert'), isNull);
    expect(editor.state.digits, '25,00');
    expect(editor.state.saving, isFalse);
    expect(editor.state.message, contains('modifiée'));
    final revisions = (await workspace.ledger.readOps(group))
        .map((row) => row.op)
        .where((op) => op.payload is ExpenseUpdated);
    expect(revisions.map((op) => op.opId), [remote.opId]);
  });

  test(
    'a unit change during save cannot reinterpret the captured amount',
    () async {
      cubit.togglePocket();
      cubit.setDigits('125');
      final saving = cubit.save('Blocked during label preparation');
      expect(cubit.state.saving, isTrue);
      cubit.setBitcoinUnit(BitcoinUnit.btc);
      cubit.setDigits('999');
      expect(cubit.state.digits, '125');
      final recorded = (await saving)!.payload as ExpenseAdded;
      expect(recorded.pocket, Pocket.sats);
      expect(recorded.amount, BigInt.from(125));
    },
  );

  test(
    'a changed rounding remainder on causal retry needs renewed consent',
    () async {
      final alice = MemberId('m0');
      final bob = MemberId('m1');
      final key = await workspace.memberPublicKey(group, alice);
      Future<ExpensesCubit> form() async {
        final projection = await workspace.project(group);
        final editor = ExpensesCubit(
          workspace,
          group,
          fiat: Currency.eur,
          pocket: Pocket.sats,
          payer: alice,
          members: projection.members,
          projection: projection,
          authorPublicKey: key,
        );
        addTearDown(editor.close);
        editor.setDigits('101');
        editor.setWeight(MemberId('m2'), 0);
        return editor;
      }

      final editor = await form();
      final before = editor.preview!.amounts;
      Map<MemberId, BigInt> after = before;
      for (var i = 0; i < 24 && after[alice] == before[alice]; i++) {
        await workspace.append(
          group,
          ExpenseAdded(
            kind: ExpenseKind.expense,
            pocket: Pocket.sats,
            amount: BigInt.two,
            payerId: alice,
            participants: [ExpenseShareSpec(memberId: bob)],
            occurredAtUtcMinute: workspace.nowMinute,
          ),
        );
        after = (await form()).preview!.amounts;
      }
      expect(
        after[alice],
        isNot(before[alice]),
        reason: 'The signed frontier changes the remainder recipient.',
      );
      final count = (await workspace.ledger.readOps(group)).length;
      expect(await editor.save(''), isNull);
      expect(editor.preview!.amounts, after);
      expect(editor.state.message, isNotNull);
      expect(await workspace.ledger.readOps(group), hasLength(count));
      expect(await editor.save(''), isNotNull);
      expect(await workspace.ledger.readOps(group), hasLength(count + 1));
    },
  );

  test('saving does not wait for a five-second historical lookup', () async {
    var lookups = 0;
    historicalQuote = (_, _) async {
      lookups++;
      await Future<void>.delayed(const Duration(seconds: 5));
      return null;
    };
    cubit.setDigits('14,05');
    final op = await cubit.save('').timeout(const Duration(seconds: 1));
    expect(op?.payload, isA<ExpenseAdded>());
    expect((op!.payload as ExpenseAdded).t0Rate, isNull);
    expect(lookups, 0);
    expect((await workspace.ledger.readOps(group)).last.op.opId, op.opId);
  });

  test(
    'cancelling split keeps a quote completed for the same pocket and time',
    () async {
      final pending = Completer<RateSnapshot?>();
      final quote = demoRate(
        Currency.eur,
        DateTime.utc(2026, 6, 13, 12),
        spot: false,
      );
      historicalQuote = (_, _) => pending.future;
      final lookup = cubit.refreshQuote();
      cubit.openSplit();
      pending.complete(quote);
      await lookup;
      expect(cubit.state.quote, same(quote));
      cubit.closeSplit(false);
      expect(cubit.state.quote, same(quote));
      expect(cubit.state.checkedQuote, isTrue);
    },
  );

  test(
    'cancelling split restarts the missing quote for the restored pocket',
    () async {
      final started = Completer<void>();
      final quote = demoRate(
        Currency.eur,
        DateTime.utc(2026, 6, 13, 12),
        spot: false,
      );
      final pending = Completer<RateSnapshot?>();
      historicalQuote = (_, _) {
        started.complete();
        return pending.future;
      };
      cubit.openSplit();
      cubit.togglePocket();
      cubit.closeSplit(false);
      expect(started.isCompleted, isTrue);
      final checked = cubit.stream.firstWhere((state) => state.checkedQuote);
      pending.complete(quote);
      expect((await checked).quote, same(quote));
    },
  );

  test('saving reuses the provisional quote already displayed', () async {
    final now = workspace.clock().toUtc();
    final rate = demoRate(Currency.eur, now, spot: false);
    final estimate = RateSnapshot(
      btcUsdLeg: rate.btcUsdLeg,
      forexLeg: rate.forexLeg,
      observedAtUtc: rate.observedAtUtc,
      finality: RateFinality.provisional,
    );
    historicalQuote = (_, _) async => estimate;
    await cubit.refreshQuote();
    cubit.setDigits('14,05');
    final saved = (await cubit.save(''))!.payload as ExpenseAdded;
    expect(saved.t0Rate?.finality, RateFinality.provisional);
    expect(saved.t0Rate?.btcToFiat, estimate.btcToFiat);
  });

  test('offline fiat expense is signed with exact minor units and a salted opening', () async {
    cubit.setDigits('14,05');
    final op = (await cubit.save('Train'))!;
    final expense = op.payload as ExpenseAdded;
    expect(expense.amount, BigInt.from(1405));
    expect(expense.t0Rate, isNull);
    final rows = await workspace.ledger.readOps(group);
    expect(rows.last.openings[CommitmentFieldId.label]!.salt32, hasLength(32));
    expect(rows.last.openings[CommitmentFieldId.label]!.value, 'Train');
    await cubit.voidExpense(op.opId);
    await workspace.ledger.merge([rows.last.entry]);
    final next = await workspace.ledger.readOps(group);
    expect(next[1].openings, isEmpty);
  });

  test(
    'fragment join binds the selected invitee before posting an expense',
    () async {
      final secrets = InMemorySecretsStore();
      final joiner = GroupWorkspace(
        ledger: MemoryLedgerStore(),
        secrets: secrets,
        keys: BagatelleKeyManager(secrets),
        syncStore: SyncStore.memory(),
        historicalQuote: (_, _) async => null,
        spotQuote: (_) async => null,
        inviteBase: Uri.https('bagatelle.app'),
      );
      try {
        final member = MemberId('m1');
        final link = await workspace.inviteLink(group, targetMemberId: member);
        expect(await joiner.join('#${link.fragment}'), group);
        final projection = await joiner.ledger.project(group);
        final claim = projection.orderedOps.last;
        expect(claim.payload, isA<MemberUpserted>());
        expect(await joiner.currentMember(group), member);
        expect(
          claim.authorXOnlyPubkeyHex,
          (projection.genesis!.payload as GroupCreated).members
              .singleWhere((slot) => slot.id == member)
              .claimXOnlyPubkeyHex,
        );
        expect(
          projection.members[member]?.authorXOnlyPubkeyHex,
          await joiner.authorPublicKey(group),
        );
        final bill = await joiner.append(
          group,
          ExpenseAdded(
            kind: ExpenseKind.expense,
            pocket: Pocket.sats,
            amount: BigInt.two,
            payerId: member,
            participants: [ExpenseShareSpec(memberId: MemberId('m0'))],
            occurredAtUtcMinute: joiner.nowMinute,
          ),
        );
        expect(bill.causalParents, contains(claim.opId));
        final book = await joiner.ledger.project(group);
        expect(book.netBalancesByPocket[Pocket.sats]?[member], BigInt.two);
      } finally {
        await joiner.dispose();
        await joiner.ledger.close();
        await joiner.syncStore.close();
        secrets.close();
      }
    },
  );

  test('opt-in legacy genesis reserves distinct invite seats', () async {
    final projection = await workspace.ledger.project(group);
    final members = projection.members;
    final inviteeKey = members[MemberId('m1')]?.claimXOnlyPubkeyHex;
    expect(members[MemberId('m1')]?.authorXOnlyPubkeyHex, isNull);
    expect(inviteeKey, isNotNull);
    expect(inviteeKey, isNot(members[MemberId('m0')]?.authorXOnlyPubkeyHex));
    expect(inviteeKey, isNot(members[MemberId('m2')]?.claimXOnlyPubkeyHex));
    expect(
      inviteeKey,
      isNot(await workspace.memberPublicKey(group, MemberId('m1'))),
    );
  });

  test('another invitation cannot bind a reserved member slot', () async {
    final m1 = MemberId('m1');
    final m2 = MemberId('m2');
    final sibling = _peer(InMemorySecretsStore());
    addTearDown(() => _closePeer(sibling));
    final link = await workspace.inviteLink(group, targetMemberId: m2);
    await sibling.join(link.fragment);
    expect(await sibling.currentMember(group), m2);
    await expectLater(sibling.claim(group, m1), throwsFormatException);
    final genesis = (await sibling.ledger.project(group)).genesis!;
    final authors = sibling.keys;
    final pair = await authors.getOrCreateMemberAuthorKeypair(group, m2);
    final signer = pair.secretKey32;
    try {
      final siblingClaim = LedgerOpCodec.sign(
        groupId: group,
        causalParents: [genesis.opId],
        hlc: CoarseHlc(0, 0),
        secretKey32: signer,
        payload: MemberUpserted(
          member: LedgerMemberSpec(
            id: m1,
            authorXOnlyPubkeyHex: encodeLowerHex(pair.xOnlyPubkey32),
          ),
        ),
      );
      await sibling.ledger.append(siblingClaim);
    } finally {
      signer.fillRange(0, signer.length, 0);
    }
    expect(
      (await sibling.ledger.project(group)).members[m1]?.claimXOnlyPubkeyHex,
      (genesis.payload as GroupCreated).members
          .singleWhere((member) => member.id == m1)
          .claimXOnlyPubkeyHex,
    );
  });

  test('generic invite uses creator authorization for a new place', () async {
    final peer = _peer(InMemorySecretsStore());
    addTearDown(() => _closePeer(peer));
    final link = await workspace.inviteLink(group);
    final decoded = InviteFragmentCodec.decode(link.fragment);
    expect(decoded.targetMemberId, isNull);
    expect(decoded.slotClaimSecret32, isNull);
    await peer.join(link.fragment);
    expect(await peer.currentMember(group), isNull);
    final newMember = MemberId('m3');
    final request = (await peer.requestNewSlot(group, newMember)).split(' ');
    await workspace.authorizeMember(group, newMember, request.last);
    final rows = await workspace.ledger.readOps(group);
    await peer.ledger.merge(rows.map((row) => row.entry));
    await peer.claim(group, newMember);
    expect(await peer.currentMember(group), newMember);
    expect(await peer.pendingMember(group), isNull);
  });

  test(
    'join sees a claim received during initial sync before rotating',
    () async {
      final slot = MemberId('m1');
      final link = await workspace.inviteLink(group, targetMemberId: slot);
      final winner = _peer(InMemorySecretsStore());
      addTearDown(() => _closePeer(winner));
      await winner.join(link.fragment);
      final entries = await winner.ledger.readOps(group);
      await workspace.configureRelays(group, [Uri.parse('wss://127.0.0.1:1')]);
      final relayLink = await workspace.inviteLink(group, targetMemberId: slot);
      final paused = _PausedSyncSecrets();
      final arriving = _peer(paused);
      addTearDown(() async {
        if (!paused.resume.isCompleted) paused.resume.complete();
        await _closePeer(arriving);
      });
      final joining = arriving.join(relayLink.fragment);
      await paused.started.future;
      expect(await arriving.currentMember(group), isNull);
      await arriving.ledger.merge(entries.map((row) => row.entry));
      paused.resume.complete();
      expect(await joining, group);
      expect(await arriving.currentMember(group), isNull);
      expect(await arriving.ledger.readOps(group), hasLength(2));
      expect(
        (await arriving.ledger.project(group))
            .members[slot]
            ?.authorXOnlyPubkeyHex,
        await winner.authorPublicKey(group),
      );
    },
  );

  test('offline pre-claim deadline does not block local writes', () async {
    final paused = _PausedSyncSecrets();
    final arriving = _peer(paused);
    addTearDown(() async {
      if (!paused.resume.isCompleted) paused.resume.complete();
      await _closePeer(arriving);
    });
    final slot = MemberId('m1');
    await workspace.configureRelays(group, [Uri.parse('wss://127.0.0.1:1')]);
    final link = await workspace.inviteLink(group, targetMemberId: slot);
    final joining = arriving.join(link.fragment);
    await paused.started.future;
    expect(await arriving.currentMember(group), isNull);
    expect(await joining.timeout(const Duration(seconds: 6)), group);
    expect(paused.resume.isCompleted, isFalse);
    expect(await arriving.currentMember(group), slot);
  });

  test(
    'local creation and relayless sync do not allocate an outer key',
    () async {
      final key = 'outer.v1/${group.toHex()}';
      expect(await workspace.secrets.read(key), isNull);
      expect(await workspace.synchronize(group), PublishResult.noRelayAccepted);
      expect(await workspace.secrets.read(key), isNull);
      final projection = await workspace.project(group);
      expect(projection.members[MemberId('m0')]?.claimXOnlyPubkeyHex, isNull);
      expect(
        projection.members[MemberId('m1')]?.claimXOnlyPubkeyHex,
        isNotNull,
      );
      expect(
        projection.members[MemberId('m2')]?.claimXOnlyPubkeyHex,
        isNotNull,
      );
    },
  );

  test('reuse projection until the journal changes', () async {
    final initial = await workspace.project(group);
    expect(identical(await workspace.project(group), initial), isTrue);
    cubit.setDigits('123');
    expect(await cubit.save('Test expense'), isNotNull);
    final updated = await workspace.project(group);
    expect(updated.orderedOps, hasLength(2));
    expect(identical(updated, initial), isFalse);
    expect(identical(await workspace.project(group), updated), isTrue);
  });

  test(
    'generic invite claims an open slot and peers verify renamed aliases',
    () async {
      final peer = _peer(InMemorySecretsStore());
      addTearDown(() => _closePeer(peer));
      final group = await workspace.create(
        title: 'Open trip',
        members: [(name: 'Alix', weight: 1), (name: 'Dom', weight: 1)],
        currency: Currency.eur,
        policy: AccountingPolicy.twoPocketFiatPreserved,
      );
      await workspace.activate(group);
      expect(await workspace.lastActiveGroup(), group);
      expect((await workspace.listGroups()).first.groupId, group);
      final link = await workspace.inviteLink(group);
      await peer.join(link.fragment);
      final dom = MemberId('m1');
      expect(await peer.currentMember(group), isNull);
      expect(
        (await peer.project(group)).members[dom]?.claimXOnlyPubkeyHex,
        isNull,
      );
      await peer.claim(group, dom);
      final lucas = await peer.addOpenMember(group, 'Lucas');
      await peer.renameMember(group, dom, 'Dominique');
      final rows = await peer.ledger.readOps(group);
      await workspace.ledger.merge(rows.map((row) => row.entry));
      final projected = await workspace.project(group);
      expect(projected.members[lucas]?.authorXOnlyPubkeyHex, isNull);
      expect(projected.aliasSourceOpByMember.keys, containsAll([dom, lucas]));
      expect(await workspace.names(group), containsPair(dom, 'Dominique'));
      expect(await workspace.names(group), containsPair(lucas, 'Lucas'));
    },
  );

  test(
    'four split modes preview exact posted shares and reject a stale edit',
    () async {
      final pocket = Pocket.fiat(Currency.eur);
      final a = MemberId('m0');
      final b = MemberId('m1');
      final c = MemberId('m2');
      Future<ExpensesCubit> form({ProjectedExpense? edit}) async {
        final projection = await workspace.project(group);
        return ExpensesCubit(
          workspace,
          group,
          fiat: Currency.eur,
          pocket: pocket,
          payer: a,
          members: projection.members,
          projection: projection,
          authorPublicKey: projection.members[a]?.authorXOnlyPubkeyHex,
          editing: edit,
        );
      }

      for (final mode in SplitMode.values) {
        final sheet = await form();
        addTearDown(sheet.close);
        sheet.setDigits('42,50');
        sheet.setCategory(ExpenseCategory.food);
        sheet.setTime(workspace.nowMinute - 1440 * 3);
        sheet.setWeight(c, 0);
        sheet.setMode(mode);
        sheet.setExact(a, '11,25');
        sheet.setExact(b, '31,25');
        sheet.setPercentage(a, '32,50');
        sheet.setPercentage(b, '67,50');
        sheet.setKind(ExpenseKind.advance);
        sheet.setKind(ExpenseKind.expense);
        await sheet.updateLabel('Restaurant');
        final preview = sheet.preview!.amounts;
        final op = (await sheet.save('Restaurant'))!;
        final payload = op.payload as ExpenseAdded;
        expect(payload.category, ExpenseCategory.food);
        expect(payload.occurredAtUtcMinute, sheet.state.time);
        expect(
          preview,
          SplitCalculator.previewMemberAmounts(
            allocationScopeId: op.opId.toHex(),
            totalAmount: payload.amount,
            participants: payload.participants,
          ),
        );
      }
      final item = (await workspace.project(group)).expenses.first;
      final editor = await form(edit: item);
      final stale = await form(edit: item);
      addTearDown(editor.close);
      addTearDown(stale.close);
      editor.setMode(SplitMode.equal);
      editor.setDigits('40');
      final change = await editor.save('Ticket corrigé');
      expect(change?.payload, isA<ExpenseUpdated>());
      expect(await stale.save('Ne doit pas écraser'), isNull);
      expect(stale.state.message, contains('modifiée'));
    },
  );

  test('pasting a BOLT11 in a title does not publish an expense', () async {
    cubit.setDigits('14,05');
    expect(await cubit.save('Invoice: lightning:lnbc25u1qqqqqqqqq'), isNull);
    expect(cubit.state.saving, isFalse);
    expect(cubit.state.message, isNotNull);
    expect(await workspace.ledger.readOps(group), hasLength(1));
  });

  test(
    'a Lightning hash is verified only with a matching disclosed preimage',
    () {
      final preimage = Uint8List(32);
      final hash = Bytes32.sha256(preimage).toHex();
      expect(lightning(hash, DateTime.utc(2026)).hasMatchingPreimage, isFalse);
      expect(
        lightning(
          '$hash ${encodeLowerHex(preimage)}',
          DateTime.utc(2026),
        ).hasMatchingPreimage,
        isTrue,
      );
      preimage[0] = 1;
      expect(
        () =>
            lightning('$hash ${encodeLowerHex(preimage)}', DateTime.utc(2026)),
        throwsFormatException,
      );
    },
  );
}
