part of 'invite.dart';

/// v2 is a bounded transport for a genesis, not a new signed ledger format.
abstract final class _CompactInvite {
  static const _checksumBytes = 8;
  static const _maxMembers = 64;
  static const _maxCharter = 768;
  static const _maxMemberId = 128;

  static Uint8List encode(GroupInvite invite) {
    final genesis = invite.genesis;
    final payload = genesis.payload as GroupCreated;
    final canonical = _genesis(
      genesis.hlc,
      genesis.authorXOnlyPubkeyHex,
      payload,
    );
    if (!_equal(canonical, genesis.unsignedCoreBytes)) {
      throw const FormatException('Invalid canonical invitation genesis');
    }
    if (payload.members.length > _maxMembers ||
        (invite.targetMemberId != null && invite._slotClaimSecret32 == null)) {
      throw const FormatException('Invalid invitation inventory');
    }
    final out = _InviteWriter();
    try {
      _writeBody(out, invite, genesis, payload);
      final body = out.take();
      try {
        final checksum = Bytes32.sha256(body).toBytes();
        return Uint8List(body.length + _checksumBytes)
          ..setRange(0, body.length, body)
          ..setRange(body.length, body.length + _checksumBytes, checksum);
      } finally {
        body.fillRange(0, body.length, 0);
      }
    } finally {
      // An exception while serializing can leave secrets in the writer.
      final remaining = out.take();
      remaining.fillRange(0, remaining.length, 0);
    }
  }

  static void _writeBody(
    _InviteWriter out,
    GroupInvite invite,
    SignedLedgerOp genesis,
    GroupCreated payload,
  ) {
    final minute = genesis.hlc.physicalUtcMinute;
    out
      ..byte(minute < 0 ? 1 : 0)
      ..number(minute.abs())
      ..number(genesis.hlc.logical)
      ..byte(switch (payload.accountingPolicy) {
        AccountingPolicy.twoPocketFiatPreserved => 0,
        AccountingPolicy.satsStandardAtT0 => 1,
      })
      ..bytes(ascii.encode(payload.defaultFiatCurrency.code))
      ..bytes(decodeLowerHex(payload.genesisNonce16, length: 16))
      ..bytes(decodeLowerHex(genesis.authorXOnlyPubkeyHex, length: 32))
      ..bytes(decodeLowerHex(genesis.signatureHex, length: 64))
      ..bytes(invite._secret)
      ..text(invite.groupTitle, _maxCharter)
      ..byte(payload.members.length);
    for (final (index, member) in payload.members.indexed) {
      final claimed = member.claimXOnlyPubkeyHex;
      final author = member.authorXOnlyPubkeyHex;
      final flag = claimed != null
          ? 3
          : author == genesis.authorXOnlyPubkeyHex
          ? 1
          : author != null
          ? 2
          : 0;
      out
        ..text(member.id.value, _maxMemberId)
        ..number(member.defaultWeight)
        ..byte(flag);
      if (flag >= 2) {
        out.bytes(decodeLowerHex((claimed ?? author)!, length: 32));
      }
      out.text(invite.members[index].localDisplayName, _maxCharter);
    }
    out.byte(invite.relays.length);
    for (final relay in invite.relays) {
      out.text(relay.toString().substring('wss://'.length), 250);
    }
    final target = invite.targetMemberId;
    final index = target == null
        ? 0
        : payload.members.indexWhere((member) => member.id == target) + 1;
    out.byte(index);
    if (index != 0) out.bytes(invite._slotClaimSecret32!);
  }

  static GroupInvite decode(Uint8List wire) {
    if (wire.length <= _checksumBytes) throw const FormatException();
    final end = wire.length - _checksumBytes;
    final body = Uint8List.sublistView(wire, 0, end);
    final checksum = Bytes32.sha256(body).toBytes();
    if (!_equal(
      Uint8List.sublistView(wire, end),
      Uint8List.sublistView(checksum, 0, _checksumBytes),
    )) {
      throw const FormatException();
    }
    final input = _InviteReader(body);
    final direction = input.byte();
    final minute = input.number();
    if (direction > 1 || (direction == 1 && minute == 0)) {
      throw const FormatException();
    }
    final hlc = CoarseHlc(direction == 0 ? minute : -minute, input.number());
    final policy = switch (input.byte()) {
      0 => AccountingPolicy.twoPocketFiatPreserved,
      1 => AccountingPolicy.satsStandardAtT0,
      _ => throw const FormatException(),
    };
    final currency = Currency.fromCode(ascii.decode(input.bytes(3)));
    final nonce = encodeLowerHex(input.bytes(16));
    final author = encodeLowerHex(input.bytes(32));
    final signature = encodeLowerHex(input.bytes(64));
    final secret = input.bytes(32);
    final title = input.text(_maxCharter);
    if (title == null) throw const FormatException();
    final count = input.byte();
    if (count == 0 || count > _maxMembers) throw const FormatException();
    final specs = <LedgerMemberSpec>[];
    final charter = <MemberCharterEntry>[];
    for (var i = 0; i < count; i++) {
      final id = MemberId(
        input.text(_maxMemberId) ?? (throw const FormatException()),
      );
      if (specs.isNotEmpty && specs.last.id.compareTo(id) >= 0) {
        throw const FormatException();
      }
      final weight = input.number();
      final flag = input.byte();
      if (flag > 3) throw const FormatException();
      final key = flag >= 2 ? encodeLowerHex(input.bytes(32)) : null;
      if (flag == 2 && key == author) throw const FormatException();
      specs.add(
        LedgerMemberSpec(
          id: id,
          defaultWeight: weight,
          authorXOnlyPubkeyHex: flag == 1
              ? author
              : flag == 2
              ? key
              : null,
          claimXOnlyPubkeyHex: flag == 3 ? key : null,
        ),
      );
      charter.add(
        MemberCharterEntry(
          id: id,
          defaultWeight: weight,
          localDisplayName: input.text(_maxCharter),
        ),
      );
    }
    final relayCount = input.byte();
    if (relayCount > 8) throw const FormatException();
    final relays = <Uri>{};
    for (var i = 0; i < relayCount; i++) {
      final hint = input.text(250);
      if (hint == null || hint.isEmpty) throw const FormatException();
      final literal = 'wss://$hint';
      final relay = Uri.parse(literal);
      if (relay.toString() != literal || !relays.add(relay)) {
        throw const FormatException();
      }
    }
    final target = input.byte();
    if (target > count) throw const FormatException();
    final claim = target == 0 ? null : input.bytes(32);
    if (!input.done) throw const FormatException();
    final payload = GroupCreated(
      genesisNonce16: nonce,
      accountingPolicy: policy,
      defaultFiatCurrency: currency,
      members: specs,
      hlc: hlc,
    );
    final core = _genesis(hlc, author, payload);
    final genesis = LedgerOpCodec.decode(
      core,
      declaredOpId: OpId.hash(core),
      signatureHex: signature,
    );
    return GroupInvite(
      groupSecret32: secret,
      groupTitle: title,
      members: charter,
      genesis: genesis,
      relays: relays,
      targetMemberId: target == 0 ? null : specs[target - 1].id,
      slotClaimSecret32: claim,
    );
  }

  static Uint8List _genesis(
    CoarseHlc time,
    String author,
    GroupCreated payload,
  ) => LedgerOpCodec.encodeUnsignedCore(
    hlc: time,
    authorXOnlyPubkeyHex: author,
    payload: payload,
  );

  static bool _equal(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    var difference = 0;
    for (var i = 0; i < a.length; i++) {
      difference |= a[i] ^ b[i];
    }
    return difference == 0;
  }
}

final class _InviteWriter {
  final _data = BytesBuilder();
  void byte(int byte) => _data.addByte(byte);
  void bytes(List<int> bytes) => _data.add(bytes);
  Uint8List take() => _data.takeBytes();

  // Use arithmetic rather than bitwise 32-bit coercion on JS.
  void number(int value) {
    if (value < 0 || value > _InviteReader.maxInteger) {
      throw const FormatException();
    }
    while (value >= 128) {
      byte(128 + value % 128);
      value ~/= 128;
    }
    byte(value);
  }

  void text(String? value, int max) {
    if (value == null) {
      byte(0);
      return;
    }
    final data = utf8.encode(value);
    if (data.length > max || value.startsWith('\uFEFF')) {
      throw const FormatException('Invalid invitation text');
    }
    number(data.length + 1);
    bytes(data);
  }
}

final class _InviteReader {
  _InviteReader(this._data);
  static const maxInteger = 9007199254740991;
  final Uint8List _data;
  var _position = 0;
  bool get done => _position == _data.length;
  int byte() {
    if (done) throw const FormatException();
    return _data[_position++];
  }

  Uint8List bytes(int size) {
    if (size < 0 || size > _data.length - _position) {
      throw const FormatException();
    }
    final start = _position;
    _position += size;
    return Uint8List.sublistView(_data, start, _position);
  }

  int number() {
    var result = 0;
    var factor = 1;
    for (var i = 0; i < 8; i++) {
      final entry = byte();
      final digit = entry % 128;
      if (digit > (maxInteger - result) ~/ factor) {
        throw const FormatException();
      }
      result += digit * factor;
      if (entry < 128) {
        if (i > 0 && digit == 0) throw const FormatException();
        return result;
      }
      factor *= 128;
    }
    throw const FormatException();
  }

  String? text(int max) {
    final size = number() - 1;
    if (size == -1) return null;
    if (size > max) throw const FormatException();
    final raw = bytes(size);
    final value = utf8.decode(raw);
    if (!_CompactInvite._equal(utf8.encode(value), raw)) {
      throw const FormatException();
    }
    return value;
  }
}
