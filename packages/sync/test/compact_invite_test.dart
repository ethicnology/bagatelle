import 'dart:convert';
import 'dart:typed_data';

import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:sync/sync.dart';
import 'package:test/test.dart';

import 'doubles.dart';

String _v2WithChecksum(Uint8List body) {
  final checksum = Bytes32.sha256(body).toBytes();
  final wire = Uint8List.fromList([...body, ...checksum.take(8)]);
  return '#bagatelle=v2.${encodeBase64Url(wire)}';
}

void main() {
  final root = genesis(inviteeReserved: true);
  GroupInvite fixture({
    String title = 'Voyage à Montréal',
    String name = 'Bób',
  }) => GroupInvite(
    groupSecret32: seed,
    groupTitle: title,
    members: [
      MemberCharterEntry(id: alice, localDisplayName: 'Alice'),
      MemberCharterEntry(id: bob, defaultWeight: 2, localDisplayName: name),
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

  for (final (label, value) in [
    ('title', 'Voyage à Montréal'),
    ('name', 'Bób'),
    ('member ID', 'm1'),
    ('relay', 'fixture.invalid/path?transport=1'),
  ]) {
    test('rejects a leading UTF-8 BOM in a v2 $label', () {
      final fragment = InviteFragmentCodec.encode(fixture()).split('.').last;
      final bytes = base64Url.decode(base64Url.normalize(fragment));
      final body = bytes.sublist(0, bytes.length - 8);
      final field = utf8.encode(value);
      final offset = Iterable<int>.generate(body.length - field.length)
          .singleWhere(
            (i) =>
                body[i] == field.length + 1 &&
                field.indexed.every(
                  (entry) => body[i + 1 + entry.$1] == entry.$2,
                ),
          );
      final altered = Uint8List.fromList([
        ...body.take(offset),
        field.length + 4,
        0xef,
        0xbb,
        0xbf,
        ...body.skip(offset + 1),
      ]);
      final malformed = _v2WithChecksum(altered);
      expect(
        () => InviteFragmentCodec.decode(malformed),
        throwsFormatException,
      );
    });
  }

  test('v2 encoding rejects a BOM in local text before emitting a link', () {
    for (final invite in [
      fixture(title: '\uFEFFVoyage'),
      fixture(name: '\uFEFFBób'),
    ]) {
      var rejected = false;
      try {
        InviteFragmentCodec.encode(invite);
      } on FormatException {
        rejected = true;
      }
      expect(rejected, isTrue);
    }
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
