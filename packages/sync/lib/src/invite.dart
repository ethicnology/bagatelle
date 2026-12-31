import 'dart:convert';
import 'dart:typed_data';

import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';

import 'payloads.dart';

part 'invite_v2.dart';

final class GroupInvite {
  GroupInvite({
    required Uint8List groupSecret32,
    required this.groupTitle,
    required Iterable<MemberCharterEntry> members,
    required this.genesis,
    required Iterable<Uri> relays,
    this.targetMemberId,
    Uint8List? slotClaimSecret32,
  }) : _secret = Uint8List.fromList(groupSecret32),
       members = List.unmodifiable(
         members.toList()..sort((a, b) => a.id.compareTo(b.id)),
       ),
       relays = List.unmodifiable(relays.toSet()) {
    final signed = genesis.payload;
    if (signed is! GroupCreated ||
        _secret.length != 32 ||
        signed.members.length != this.members.length ||
        this.relays.length > 8 ||
        this.relays.any(
          (url) =>
              url.scheme != 'wss' ||
              url.host.isEmpty ||
              url.userInfo.isNotEmpty ||
              url.hasFragment ||
              url.toString().length > 256,
        )) {
      throw const FormatException('Invalid group invite');
    }
    for (var index = 0; index < this.members.length; index++) {
      final local = this.members[index];
      final bound = signed.members[index];
      if (local.id != bound.id || local.defaultWeight != bound.defaultWeight) {
        throw const FormatException('Invite charter does not match genesis');
      }
    }
    if (_charter().length > 768) {
      throw const FormatException('Invite charter exceeds its size budget');
    }
    final target = targetMemberId;
    if ((target == null) != (slotClaimSecret32 == null)) {
      throw const FormatException('Incomplete slot claim');
    }
    if (target != null && slotClaimSecret32 != null) {
      final member = signed.members.where((member) => member.id == target);
      final key = const Secp256k1Adapter().deriveXOnlyPubkey(slotClaimSecret32);
      final publicKey = encodeLowerHex(key);
      if (member.singleOrNull?.claimXOnlyPubkeyHex != publicKey ||
          publicKey == genesis.authorXOnlyPubkeyHex) {
        throw const FormatException('Slot claim does not match genesis');
      }
      _slotClaimSecret32 = Uint8List.fromList(slotClaimSecret32);
    }
  }

  final Uint8List _secret;
  final String groupTitle;
  final List<MemberCharterEntry> members;
  final SignedLedgerOp genesis;
  final List<Uri> relays;
  final MemberId? targetMemberId;
  Uint8List? _slotClaimSecret32;
  Uint8List? get slotClaimSecret32 => _slotClaimSecret32?.sublist(0);

  /// Transfers ownership of the only stored copy to the caller for zeroing.
  Uint8List? takeSlotClaimSecret32() {
    final secret = _slotClaimSecret32;
    _slotClaimSecret32 = null;
    return secret;
  }

  Uint8List get groupSecret32 => Uint8List.fromList(_secret);
  GroupId get groupId => genesis.groupId;
  AccountingPolicy get accountingPolicy =>
      (genesis.payload as GroupCreated).accountingPolicy;
  Currency get defaultFiatCurrency =>
      (genesis.payload as GroupCreated).defaultFiatCurrency;

  /// Initializes local metadata and genesis without any relay connection.
  /// Reopening an invite never overwrites an existing charter or group key.
  Future<void> join(
    GroupLedgerStore ledger,
    BagatelleKeyManager keys, {
    Future<void> Function()? beforeCommit,
  }) async {
    final existing = await keys.loadGroupSecret(groupId);
    if (existing != null) {
      try {
        if (!_sameSecret(existing, _secret)) {
          throw const FormatException(
            'Invite conflicts with the saved group key',
          );
        }
      } finally {
        existing.fillRange(0, existing.length, 0);
      }
    }
    if (existing == null) await keys.saveGroupSecret(groupId, _secret);
    await keys.flush();
    final durable = await keys.loadGroupSecret(groupId);
    try {
      if (durable == null || !_sameSecret(durable, _secret)) {
        throw StateError('Durable group key differs from invite');
      }
    } finally {
      durable?.fillRange(0, durable.length, 0);
    }
    await beforeCommit?.call();
    await ledger.mergeWithLocalGroup(
      [LedgerOpEntry(genesis)],
      groupId,
      (saved) =>
          saved ??
          LocalLedgerGroup(
            groupId: groupId,
            localTitle: groupTitle,
            charterJson: jsonEncode({
              'members': [
                for (final member in members)
                  [
                    member.id.value,
                    member.defaultWeight,
                    member.localDisplayName,
                  ],
              ],
            }),
            localPrivateRefsJson: '{}',
            createdAtUtcMinute: genesis.hlc.physicalUtcMinute,
          ),
    );
  }

  // Use genesis order to avoid repeating IDs/weights in the bounded charter.
  Uint8List _charter() => jsonBytes([
    groupTitle,
    ...members.map((member) => member.localDisplayName),
  ]);
}

abstract final class InviteFragmentCodec {
  static const _prefix = 'bagatelle=v1.';
  static const _routePrefix = '/join/v1.';
  static const _compactPrefix = 'bagatelle=v2.';
  static const _compactRoutePrefix = '/join/v2.';
  static const _maxFragment = 16000;

  static String encode(GroupInvite invite) {
    final bytes = _CompactInvite.encode(invite);
    try {
      final fragment = '#$_compactPrefix${encodeBase64Url(bytes)}';
      if (fragment.length > _maxFragment) {
        throw const FormatException('Invite exceeds its size budget');
      }
      return fragment;
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }

  static GroupInvite decode(String fragment) {
    try {
      if (fragment.length > _maxFragment) throw const FormatException();
      final bare = fragment.startsWith('#') ? fragment.substring(1) : fragment;
      for (final prefix in [_compactPrefix, _compactRoutePrefix]) {
        if (!bare.startsWith(prefix)) continue;
        final value = bare.substring(prefix.length);
        final bytes = decodeVariableBase64Url(value);
        try {
          return _CompactInvite.decode(bytes);
        } finally {
          bytes.fillRange(0, bytes.length, 0);
        }
      }
      final prefix = bare.startsWith(_prefix) ? _prefix : _routePrefix;
      if (!bare.startsWith(prefix)) throw const FormatException();
      final bytes = decodeVariableBase64Url(bare.substring(prefix.length));
      final Object? json;
      try {
        json = decodeJson(bytes);
      } finally {
        bytes.fillRange(0, bytes.length, 0);
      }
      if (json case [
        final String secret,
        final List<Object?> signed,
        final List<Object?> charter,
        final List<Object?> relays,
        ...final claim,
      ]) {
        final (target, claimBytes) = switch (claim) {
          [] => (null, null),
          [[final String id, final String key]] => (
            MemberId(id),
            decodeBase64Url(key, length: 32),
          ),
          _ => throw const FormatException(),
        };
        try {
          final group = GroupId.fromHex(signed.first as String);
          final genesis = LedgerWireCodec.decodeEntry(
            signed,
            group,
            allowOpenings: false,
          ).op;
          final payload = genesis.payload as GroupCreated;
          if (charter.length != payload.members.length + 1 ||
              jsonBytes(charter).length > 768) {
            throw const FormatException();
          }
          final groupSecret = decodeBase64Url(secret, length: 32);
          try {
            return GroupInvite(
              groupSecret32: groupSecret,
              genesis: genesis,
              groupTitle: charter.first as String,
              members: [
                for (var i = 0; i < payload.members.length; i++)
                  MemberCharterEntry(
                    id: payload.members[i].id,
                    defaultWeight: payload.members[i].defaultWeight,
                    localDisplayName: charter[i + 1] as String?,
                  ),
              ],
              relays: relays.cast<String>().map(Uri.parse),
              targetMemberId: target,
              slotClaimSecret32: claimBytes,
            );
          } finally {
            groupSecret.fillRange(0, groupSecret.length, 0);
          }
        } finally {
          claimBytes?.fillRange(0, claimBytes.length, 0);
        }
      }
      throw const FormatException();
    } on Object {
      throw const FormatException('Invalid group invite');
    }
  }
}

// A local consistency check, never exposed as a remote authentication oracle.
bool _sameSecret(Uint8List ours, Uint8List theirs) {
  var different = 0;
  for (var i = 0; i < ours.length; i++) {
    different |= ours[i] ^ theirs[i];
  }
  return different == 0;
}
