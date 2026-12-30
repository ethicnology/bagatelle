import 'dart:convert';
import 'dart:typed_data';

import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:sync/sync.dart';
import 'package:test/test.dart';

import 'doubles.dart';

void main() {
  final root = genesis(inviteeReserved: true);
  GroupInvite fixture() => GroupInvite(
    groupSecret32: seed,
    groupTitle: 'Voyage à Montréal',
    members: [
      MemberCharterEntry(id: alice, localDisplayName: 'Alice'),
      MemberCharterEntry(id: bob, defaultWeight: 2, localDisplayName: 'Bób'),
    ],
    genesis: root,
    relays: [Uri.parse('wss://fixture.invalid/path?transport=1')],
    targetMemberId: bob,
    slotClaimSecret32: fixtureScalar(4),
  );

  test('v2 preserves canonical genesis, members, relays and reserved seat', () {
    final link = InviteFragmentCodec.encode(fixture());
    expect(link.startsWith('#bagatelle=v2.'), isTrue);
    final decoded = InviteFragmentCodec.decode(link);
    expect(decoded.groupId, root.groupId);
    expect(
      decoded.genesis.unsignedCoreBytes,
      orderedEquals(root.unsignedCoreBytes),
    );
    expect(decoded.genesis.signatureHex == root.signatureHex, isTrue);
    expect(decoded.members.map((member) => member.localDisplayName), [
      'Alice',
      'Bób',
    ]);
    expect(decoded.targetMemberId, bob);
    expect(
      Bytes32(decoded.takeSlotClaimSecret32()!) == Bytes32(fixtureScalar(4)),
      isTrue,
    );
    expect(
      decoded.relays.single.toString(),
      'wss://fixture.invalid/path?transport=1',
    );
  });

  test('legacy JSON fragments and legacy routes still open', () {
    final wire = encodeBase64Url(
      utf8.encode(
        jsonEncode([
          encodeBase64Url(seed),
          LedgerWireCodec.encodeEntry(LedgerOpEntry(root)),
          ['Voyage à Montréal', 'Alice', 'Bób'],
          ['wss://fixture.invalid/path?transport=1'],
          [bob.value, encodeBase64Url(fixtureScalar(4))],
        ]),
      ),
    );
    for (final prefix in ['#bagatelle=v1.', '/join/v1.']) {
      final decoded = InviteFragmentCodec.decode('$prefix$wire');
      expect(decoded.groupId, root.groupId);
      expect(decoded.targetMemberId, bob);
    }
  });

  test('rejects every truncated length and a bit flip at every offset', () {
    final fragment = InviteFragmentCodec.encode(fixture());
    final bytes = base64Url.decode(
      base64Url.normalize(fragment.split('.').last),
    );
    void reject(Uint8List value) => expect(
      () =>
          InviteFragmentCodec.decode('#bagatelle=v2.${encodeBase64Url(value)}'),
      throwsFormatException,
    );
    for (var i = 0; i < bytes.length; i++) {
      reject(Uint8List.sublistView(bytes, 0, i));
      final corrupt = Uint8List.fromList(bytes);
      corrupt[i] ^= 1;
      reject(corrupt);
    }
    expect(
      () => InviteFragmentCodec.decode(fragment.replaceFirst('=v2.', '=v3.')),
      throwsFormatException,
    );
  });

  test('checksum is not authority: malformed fields and changed keys still fail', () {
    final wire = InviteFragmentCodec.encode(fixture()).split('.').last;
    final raw = base64Url.decode(base64Url.normalize(wire));
    final body = raw.sublist(0, raw.length - 8);
    void reject(Uint8List value) {
      final checksum = Bytes32.sha256(value).toBytes();
      expect(
        () => InviteFragmentCodec.decode(
          '#bagatelle=v2.${encodeBase64Url(Uint8List.fromList([...value, ...checksum.take(8)]))}',
        ),
        throwsFormatException,
      );
    }

    // v2 prelude: sign, two 1-byte HLC components, policy, currency, nonce,
    // author, signature, and group key in this fixture.
    const titleOffset = 151;
    expect(body[titleOffset + 1], 'V'.codeUnitAt(0));
    reject(Uint8List.fromList(body)..[titleOffset + 1] = 0xff);
    reject(
      Uint8List.fromList(body)
        ..[titleOffset] = 0xff
        ..[titleOffset + 1] = 0x7f,
    );
    reject(Uint8List.fromList(body)..[55] ^= 1);
    reject(
      Uint8List.fromList(body)
        ..setRange(body.length - 32, body.length, fixtureScalar(3)),
    );
    reject(Uint8List.fromList([...body, 0]));
  });
}
