import 'dart:convert';
import 'dart:typed_data';

import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';

import 'payloads.dart';

final class GroupInvite {
  GroupInvite({
    required Uint8List groupSecret32,
    required this.groupTitle,
    required Iterable<MemberCharterEntry> members,
    required this.genesis,
    required Iterable<Uri> relays,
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
  }

  final Uint8List _secret;
  final String groupTitle;
  final List<MemberCharterEntry> members;
  final SignedLedgerOp genesis;
  final List<Uri> relays;
  Uint8List get groupSecret32 => Uint8List.fromList(_secret);
  GroupId get groupId => genesis.groupId;
  AccountingPolicy get accountingPolicy =>
      (genesis.payload as GroupCreated).accountingPolicy;
  Currency get defaultFiatCurrency =>
      (genesis.payload as GroupCreated).defaultFiatCurrency;

  /// Initializes local metadata and genesis without any relay connection.
  /// Reopening an invite never overwrites an existing charter or group key.
  Future<void> join(LedgerRepository ledger, BagatelleKeyManager keys) async {
    final existing = await keys.loadGroupSecret(groupId);
    if (existing != null && !_sameSecret(existing, _secret)) {
      throw const FormatException('Invite conflicts with the saved group key');
    }
    if (existing == null) await keys.saveGroupSecret(groupId, _secret);
    await ledger.append(genesis);
    if (await ledger.readLocalGroup(groupId) == null) {
      await ledger.saveLocalGroup(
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
  static const _maxFragment = 16000;

  static String encode(GroupInvite invite) {
    final fragment =
        '#$_prefix${encodeBase64Url(jsonBytes([encodeBase64Url(invite._secret), LedgerWireCodec.encodeEntry(LedgerOpEntry(invite.genesis)), decodeJson(invite._charter()), invite.relays.map((url) => url.toString()).toList()]))}';
    if (fragment.length > _maxFragment) {
      throw const FormatException('Invite exceeds its size budget');
    }
    return fragment;
  }

  static GroupInvite decode(String fragment) {
    try {
      if (fragment.length > _maxFragment) throw const FormatException();
      final bare = fragment.startsWith('#') ? fragment.substring(1) : fragment;
      final prefix = bare.startsWith(_prefix) ? _prefix : _routePrefix;
      if (!bare.startsWith(prefix)) throw const FormatException();
      final json = decodeJson(
        decodeVariableBase64Url(bare.substring(prefix.length)),
      );
      if (json case [
        final String secret,
        final List<Object?> signed,
        final List<Object?> charter,
        final List<Object?> relays,
      ]) {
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
        return GroupInvite(
          groupSecret32: decodeBase64Url(secret, length: 32),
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
        );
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
