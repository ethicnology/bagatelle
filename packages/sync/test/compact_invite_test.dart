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

  test('v1 and v2 agree at the charter, member and relay bounds', () {
    const count = 64;
    const charterBytes = 768;
    final clock = CoarseHlc(-20000, 257);
    final members = [
      for (var n = 0; n < count; n++)
        LedgerMemberSpec(
          id: MemberId('m$n'),
          defaultWeight: n + 1,
          authorXOnlyPubkeyHex: switch (n) {
            0 => pubkey(3),
            1 => pubkey(4),
            _ => null,
          },
          claimXOnlyPubkeyHex: n == count - 1 ? pubkey(5) : null,
        ),
    ];
    final genesis = LedgerOpCodec.sign(
      hlc: clock,
      payload: GroupCreated(
        genesisNonce16: '000102030405060708090a0b0c0d0e0f',
        accountingPolicy: AccountingPolicy.satsStandardAtT0,
        defaultFiatCurrency: Currency.eur,
        members: members,
        hlc: clock,
      ),
      secretKey32: fixtureScalar(3),
      auxRand32: Uint8List(32),
    );
    const titlePrefix = 'Fête 🚀';
    final names = List<String?>.filled(count, null)
      ..[0] = '𐐷'
      ..[1] = ''
      ..[count - 1] = '旅 🧳';
    final baseLength = utf8.encode(jsonEncode([titlePrefix, ...names])).length;
    final title = titlePrefix + 'x' * (charterBytes - baseLength);
    final charter = [title, ...names];
    expect(utf8.encode(jsonEncode(charter)), hasLength(charterBytes));
    final relays = [
      for (var n = 0; n < 8; n++)
        'wss://relay$n.invalid/${'p' * (256 - 'wss://relay$n.invalid/'.length)}',
    ];
    expect(relays.map((relay) => relay.length), everyElement(256));

    for (final targeted in [false, true]) {
      final target = targeted ? members.last.id : null;
      final claim = targeted ? fixtureScalar(5) : null;
      final legacy = encodeBase64Url(
        utf8.encode(
          jsonEncode([
            encodeBase64Url(seed),
            LedgerWireCodec.encodeEntry(LedgerOpEntry(genesis)),
            charter,
            relays,
            if (target != null) [target.value, encodeBase64Url(claim!)],
          ]),
        ),
      );
      final v1 = InviteFragmentCodec.decode('#bagatelle=v1.$legacy');
      final compact = InviteFragmentCodec.encode(v1);
      final v2 = InviteFragmentCodec.decode(compact);

      expect(v2.groupId, genesis.groupId);
      expect(v2.genesis.opId, v1.genesis.opId);
      expect(v2.genesis.unsignedCoreBytes, v1.genesis.unsignedCoreBytes);
      expect(v2.genesis.signatureHex == v1.genesis.signatureHex, isTrue);
      expect(v2.groupTitle, title);
      expect(v2.accountingPolicy, v1.accountingPolicy);
      expect(v2.defaultFiatCurrency, v1.defaultFiatCurrency);
      expect(Bytes32(v2.groupSecret32) == Bytes32(seed), isTrue);
      expect(v2.members, hasLength(count));
      expect(v2.members.map((member) => member.id), members.map((m) => m.id));
      expect(
        v2.members.map((member) => member.defaultWeight),
        members.map((m) => m.defaultWeight),
      );
      expect(v2.members.map((member) => member.localDisplayName), names);
      expect(v2.relays.map((uri) => uri.toString()), relays);
      expect(v2.targetMemberId, target);
      expect(InviteFragmentCodec.encode(v2) == compact, isTrue);
      final recovered = v2.takeSlotClaimSecret32();
      if (claim == null) {
        expect(recovered, isNull);
      } else {
        expect(
          recovered != null && Bytes32(recovered) == Bytes32(claim),
          isTrue,
        );
        recovered?.fillRange(0, recovered.length, 0);
        claim.fillRange(0, claim.length, 0);
      }
      final legacyClaim = v1.takeSlotClaimSecret32();
      legacyClaim?.fillRange(0, legacyClaim.length, 0);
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
