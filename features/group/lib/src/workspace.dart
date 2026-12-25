import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';
import 'package:sync/sync.dart';

typedef HistoricalQuote = Future<RateSnapshot?> Function(Currency, int);
typedef SpotQuote = Future<RateSnapshot?> Function(Currency);

final class GroupWorkspace {
  GroupWorkspace({
    required this.ledger,
    required this.secrets,
    required this.keys,
    required this.syncStore,
    required this.historicalQuote,
    required this.spotQuote,
    required this.inviteBase,
    DateTime Function()? clock,
    this.temporary = false,
  }) : clock = clock ?? DateTime.now;

  final GroupLedgerStore ledger;
  final SecretsStore secrets;
  final BagatelleKeyManager keys;
  final SyncStore syncStore;
  final HistoricalQuote historicalQuote;
  final SpotQuote spotQuote;
  final Uri inviteBase;
  final DateTime Function() clock;
  final bool temporary;
  final _channels = <GroupId, (GroupSyncEngine, List<RelayConnection>)>{};
  final _changes = StreamController<GroupId>.broadcast();
  Stream<GroupId> get changes => _changes.stream;
  Future<void> _tail = Future.value();
  bool _closing = false;

  int get nowMinute => CoarseHlc.utcMinute(clock());

  Future<T> _serial<T>(Future<T> Function() action) {
    if (_closing) return Future.error(StateError('Closed group workspace'));
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  String _entry(GroupId group, String key) =>
      'workspace.v1/${group.toHex()}/$key';

  Future<Object?> _read(GroupId group, String key) async {
    final bytes = await secrets.read(_entry(group, key));
    return bytes == null ? null : jsonDecode(utf8.decode(bytes));
  }

  Future<void> _write(GroupId group, String key, Object value) =>
      secrets.write(_entry(group, key), utf8.encode(jsonEncode(value)));

  Future<GroupId> create({
    required String title,
    required List<({String name, int weight})> members,
    required Currency currency,
    required AccountingPolicy policy,
    bool bindAllMembers = false,
  }) => _serial(() async {
    if (title.trim().isEmpty ||
        members.isEmpty ||
        members.any((member) => member.name.trim().isEmpty)) {
      throw const FormatException('Missing group title or member');
    }
    final seed = GroupId.hash(randomBytes(32));
    final charter = [
      for (final (index, member) in members.indexed)
        MemberCharterEntry(
          id: MemberId('m$index'),
          localDisplayName: member.name.trim(),
          defaultWeight: member.weight,
        ),
    ];
    final authors = <MemberId, Secp256k1Keypair>{
      for (final (index, member) in charter.indexed)
        if (index == 0 || bindAllMembers)
          member.id: await keys.getOrCreateMemberAuthorKeypair(seed, member.id),
    };
    final author = authors[charter.first.id]!;
    final hlc = CoarseHlc(nowMinute, 0);
    final genesis = LedgerOpCodec.sign(
      hlc: hlc,
      secretKey32: author.secretKey32,
      payload: GroupCreated(
        genesisNonce16: encodeLowerHex(randomBytes(16)),
        accountingPolicy: policy,
        defaultFiatCurrency: currency,
        members: [
          for (final member in charter)
            LedgerMemberSpec(
              id: member.id,
              defaultWeight: member.defaultWeight,
              authorXOnlyPubkeyHex: switch (authors[member.id]) {
                final pair? => encodeLowerHex(pair.xOnlyPubkey32),
                null => null,
              },
            ),
        ],
        hlc: hlc,
      ),
    );
    final invite = GroupInvite(
      groupSecret32: randomBytes(32),
      groupTitle: title.trim(),
      members: charter,
      genesis: genesis,
      relays: const [],
    );
    for (final item in authors.entries) {
      await secrets.write(
        _entry(invite.groupId, 'author/${item.key.value}'),
        item.value.secretKey32,
      );
    }
    await _write(invite.groupId, 'me', charter.first.id.value);
    await invite.join(ledger, keys);
    _changes.add(invite.groupId);
    return invite.groupId;
  });

  Future<GroupId> join(String fragment) {
    try {
      return _join(InviteFragmentCodec.decode(_fragment(fragment)));
    } on Object catch (error, stack) {
      return Future.error(error, stack);
    }
  }

  Future<GroupId> _join(GroupInvite invite) => _serial(() async {
    await invite.join(ledger, keys);
    if (await _read(invite.groupId, 'relays') == null) {
      await _write(
        invite.groupId,
        'relays',
        invite.relays.map((r) => r.toString()).toList(),
      );
    }
    _changes.add(invite.groupId);
    return invite.groupId;
  });

  Future<void> claim(GroupId group, MemberId member) => _serial(() async {
    final projection = await ledger.project(group);
    final spec = projection.members[member];
    if (spec == null) throw const FormatException('Unknown member');
    final publicKey = await memberPublicKey(group, member);
    if (spec.authorXOnlyPubkeyHex == null) {
      await _append(
        group,
        MemberUpserted(
          member: LedgerMemberSpec(
            id: member,
            authorXOnlyPubkeyHex: publicKey,
            defaultWeight: spec.defaultWeight,
          ),
        ),
        member: member,
        projection: projection,
      );
    } else if (spec.authorXOnlyPubkeyHex != publicKey) {
      throw const FormatException('This slot already has a signing key');
    }
    await _write(group, 'me', member.value);
    if (await pendingMember(group) == member) {
      await secrets.delete(_entry(group, 'pendingMember'));
    }
    _changes.add(group);
  });

  Future<MemberId?> currentMember(GroupId group) async =>
      switch (await _read(group, 'me')) {
        final String id => MemberId(id),
        _ => null,
      };

  Future<MemberId?> pendingMember(GroupId group) async =>
      switch (await _read(group, 'pendingMember')) {
        final String id => MemberId(id),
        _ => null,
      };

  Future<String> requestNewSlot(GroupId group, MemberId requested) =>
      _serial(() async {
        final projection = await ledger.project(group);
        if (projection.members.containsKey(requested)) {
          throw const FormatException('The requested member already exists');
        }
        final key = await memberPublicKey(group, requested);
        await _write(group, 'pendingMember', requested.value);
        return '${requested.value} $key';
      });

  Future<Uint8List> _author(GroupId group, MemberId member) async =>
      await secrets.read(_entry(group, 'author/${member.value}')) ??
      (await keys.getOrCreateMemberAuthorKeypair(group, member)).secretKey32;

  Future<String?> authorPublicKey(GroupId group) async {
    final member = await currentMember(group);
    if (member == null) return null;
    return memberPublicKey(group, member);
  }

  Future<String> memberPublicKey(GroupId group, MemberId member) async {
    final private = await _author(group, member);
    try {
      return encodeLowerHex(
        const Secp256k1Adapter().deriveXOnlyPubkey(private),
      );
    } finally {
      private.fillRange(0, private.length, 0);
    }
  }

  /// Only the current key of the charter creator can authorize a new slot.
  Future<void> authorizeMember(
    GroupId group,
    MemberId member,
    String publicKey,
  ) => _serial(() async {
    decodeLowerHex(publicKey, length: 32);
    final projection = await ledger.project(group);
    final genesis = projection.genesis;
    final memberId = await currentMember(group);
    final creator = genesis == null
        ? null
        : (genesis.payload as GroupCreated).members
              .where(
                (spec) =>
                    spec.authorXOnlyPubkeyHex == genesis.authorXOnlyPubkeyHex,
              )
              .singleOrNull;
    if (creator == null || memberId != creator.id) {
      throw StateError('Only the charter author can authorize another member');
    }
    if (projection.members.containsKey(member)) {
      throw StateError('An existing slot must claim its own key');
    }
    if (projection.members.values.any(
      (spec) => spec.authorXOnlyPubkeyHex == publicKey,
    )) {
      throw StateError('This signing key is already bound');
    }
    await _append(
      group,
      MemberUpserted(
        member: LedgerMemberSpec(id: member, authorXOnlyPubkeyHex: publicKey),
      ),
      member: creator.id,
      projection: projection,
    );
  });

  Future<SignedLedgerOp> append(
    GroupId group,
    LedgerOpPayload payload, {
    Map<CommitmentFieldId, FieldOpening> openings = const {},
    MemberId? demoAuthor,
  }) => _serial(() async {
    final member = demoAuthor ?? await currentMember(group);
    if (member == null) throw StateError('Select a member before writing');
    return _append(
      group,
      payload,
      member: member,
      projection: await ledger.project(group),
      openings: openings,
    );
  });

  Future<SignedLedgerOp> _append(
    GroupId group,
    LedgerOpPayload payload, {
    required MemberId member,
    required GroupProjection projection,
    Map<CommitmentFieldId, FieldOpening> openings = const {},
  }) async {
    final parents = {for (final op in projection.orderedOps) op.opId};
    var maxClock = CoarseHlc(nowMinute, 0);
    for (final op in projection.orderedOps) {
      parents.removeAll(op.causalParents);
      if (op.hlc.compareTo(maxClock) > 0) maxClock = op.hlc;
    }
    final key = await _author(group, member);
    try {
      final op = LedgerOpCodec.sign(
        groupId: group,
        causalParents: parents,
        hlc: maxClock.tick(nowMinute),
        secretKey32: key,
        payload: payload,
      );
      final spec = projection.members[member];
      final firstClaim = switch (payload) {
        MemberUpserted(member: final claim) =>
          spec != null &&
              spec.authorXOnlyPubkeyHex == null &&
              claim.id == member &&
              claim.authorXOnlyPubkeyHex == op.authorXOnlyPubkeyHex,
        _ => false,
      };
      if (!firstClaim &&
          spec?.authorXOnlyPubkeyHex != op.authorXOnlyPubkeyHex) {
        throw StateError('Select a member bound to this signing key');
      }
      await ledger.append(op, openings: openings);
      _changes.add(group);
      return op;
    } finally {
      key.fillRange(0, key.length, 0);
    }
  }

  Future<Map<MemberId, String>> names(GroupId group) async {
    final local = await ledger.readLocalGroup(group);
    if (local == null) return {};
    final data = jsonDecode(local.charterJson);
    return {
      if (data case {'members': final List<Object?> members})
        for (final member in members)
          if (member case [final String id, int _, final String name])
            MemberId(id): name,
    };
  }

  Future<List<Uri>> relays(GroupId group) async =>
      switch (await _read(group, 'relays')) {
        final List<Object?> data => [
          for (final item in data.whereType<String>()) Uri.parse(item),
        ],
        _ => [],
      };

  Future<void> configureRelays(GroupId group, List<Uri> urls) =>
      _serial(() async {
        final normalized = urls.toSet();
        if (normalized.length > 8 ||
            normalized.any(
              (url) =>
                  url.scheme != 'wss' ||
                  url.host.isEmpty ||
                  url.userInfo.isNotEmpty ||
                  url.hasFragment ||
                  url.toString().length > 256,
            )) {
          throw const FormatException('Invalid relay list');
        }
        await _closeEngine(group);
        await _write(
          group,
          'relays',
          normalized.map((url) => url.toString()).toList(),
        );
        _changes.add(group);
      });

  Future<GroupSyncEngine> _engine(GroupId group) async {
    if (_channels[group] case final current?) return current.$1;
    final secret = await keys.loadGroupSecret(group);
    if (secret == null) throw StateError('Missing group capability');
    try {
      final connections = (await relays(group))
          .map(RelayConnection.new)
          .toList();
      final engine = GroupSyncEngine(
        groupId: group,
        groupSecret32: secret,
        ledger: RepositorySyncLedger(ledger),
        store: syncStore,
        secretsStore: secrets,
        relays: connections,
      );
      _channels[group] = (engine, connections);
      return engine;
    } finally {
      secret.fillRange(0, secret.length, 0);
    }
  }

  Future<PublishResult> synchronize(GroupId group) => _serial(() async {
    final result = await (await _engine(group)).syncOnce();
    _changes.add(group);
    return result;
  });

  Future<DurabilityState> durability(GroupId group) => _serial(
    () async => temporary
        ? DurabilityState.temporaryBrowserSession
        : await (await _engine(group)).durability(),
  );

  Future<Uri> inviteLink(GroupId group) async {
    final projection = await ledger.project(group);
    final genesis = projection.genesis!;
    final local = await ledger.readLocalGroup(group);
    final display = await names(group);
    final secret = await keys.loadGroupSecret(group);
    if (secret == null) throw StateError('Missing group capability');
    try {
      final invite = GroupInvite(
        groupSecret32: secret,
        groupTitle: local!.localTitle,
        members: [
          for (final member in (genesis.payload as GroupCreated).members)
            MemberCharterEntry(
              id: member.id,
              localDisplayName: display[member.id] ?? member.id.value,
              defaultWeight: member.defaultWeight,
            ),
        ],
        genesis: genesis,
        relays: await relays(group),
      );
      return inviteBase.replace(
        fragment: InviteFragmentCodec.encode(invite).substring(1),
      );
    } finally {
      secret.fillRange(0, secret.length, 0);
    }
  }

  Future<void> storePrivateReference(GroupId group, OpId opId, String ref) =>
      _write(group, 'ref/${opId.toHex()}', ref);

  Future<String?> privateReference(GroupId group, OpId opId) async =>
      await _read(group, 'ref/${opId.toHex()}') as String?;

  Future<BagatelleBackupSnapshot> exportBackup(GroupId group) async =>
      (await _backupCodec(group)).export(ledger, group);

  Future<void> noteBackup(GroupId group, String frontier) => _serial(() async {
    await (await _engine(group)).noteBackupExported(frontier);
    _changes.add(group);
  });

  Future<void> importBackup(GroupId group, Uint8List bytes) =>
      _serial(() async {
        await (await _backupCodec(group))
            .importAndMerge(bytes, groupId: group, ledger: ledger);
        _changes.add(group);
      });

  Future<BagatelleBackupCodec> _backupCodec(GroupId group) async {
    final secret = await keys.loadGroupSecret(group);
    if (secret == null) throw StateError('Missing group capability');
    try {
      return BagatelleBackupCodec(secret);
    } finally {
      secret.fillRange(0, secret.length, 0);
    }
  }

  Future<void> _closeEngine(GroupId group) async {
    if (_channels.remove(group) case final entry?) {
      for (final relay in entry.$2) {
        relay.close();
      }
      await entry.$1.close();
    }
  }

  Future<void> dispose() async {
    _closing = true;
    await _tail;
    for (final group in _channels.keys.toList()) {
      await _closeEngine(group);
    }
    await _changes.close();
  }
}

String _fragment(String value) {
  final trimmed = value.trim();
  if (trimmed.startsWith('#')) return trimmed;
  if (trimmed.startsWith('bagatelle=')) return '#$trimmed';
  final uri = Uri.tryParse(trimmed);
  return uri != null && uri.hasFragment ? '#${uri.fragment}' : trimmed;
}

Uint8List randomBytes(int length) {
  final random = Random.secure();
  return Uint8List.fromList(List.generate(length, (_) => random.nextInt(256)));
}
