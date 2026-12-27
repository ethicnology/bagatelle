part of 'ledger_op.dart';

typedef _Json = Map<String, Object?>;

/// The v1 ledger format. Only unsigned core bytes are hashed and signed.
abstract final class LedgerOpCodec {
  static const _curve = Secp256k1Adapter();

  static GroupId genesisGroupId({
    required GroupCreated payload,
    required String authorXOnlyPubkeyHex,
  }) => GroupId.hash(
    encodeUnsignedCore(
      hlc: payload.hlc,
      authorXOnlyPubkeyHex: authorXOnlyPubkeyHex,
      payload: payload,
    ),
  );

  static Uint8List encodeUnsignedCore({
    GroupId? groupId,
    Iterable<OpId> causalParents = const [],
    required CoarseHlc hlc,
    required String authorXOnlyPubkeyHex,
    required LedgerOpPayload payload,
  }) {
    decodeLowerHex(authorXOnlyPubkeyHex, length: 32);
    final parents = causalParents.toList()..sort();
    if (parents.toSet().length != parents.length) {
      throw const FormatException('Duplicate causal parents');
    }
    if (payload is GroupCreated) {
      if (groupId != null || parents.isNotEmpty || hlc != payload.hlc) {
        throw const FormatException('Invalid genesis envelope');
      }
    } else if (groupId == null || parents.isEmpty) {
      throw const FormatException(
        'A non-genesis core needs a group and parents',
      );
    }
    return _encodeJson({
      'authorXOnlyPubkeyHex': authorXOnlyPubkeyHex,
      'causalParents': parents.map((id) => id.toHex()).toList(),
      if (groupId != null) 'groupId': groupId.toHex(),
      'hlc': {
        'logical': _smallWire(hlc.logical),
        'physicalUtcMinute': _smallWire(hlc.physicalUtcMinute),
      },
      'payload': _writePayload(payload),
    });
  }

  static Uint8List encode(SignedLedgerOp op) => op.unsignedCoreBytes;

  /// Serializes an unsigned payload for local signing workers, not for sync.
  static String encodePayloadForSigning(LedgerOpPayload payload) =>
      jsonEncode(_writePayload(payload));

  static LedgerOpPayload decodePayloadForSigning(
    String encoded, {
    required CoarseHlc hlc,
  }) => _readPayload(_object(jsonDecode(encoded)), hlc);

  static SignedLedgerOp sign({
    GroupId? groupId,
    Iterable<OpId> causalParents = const [],
    required CoarseHlc hlc,
    required LedgerOpPayload payload,
    required Uint8List secretKey32,
    Uint8List? auxRand32,
  }) {
    late final Uint8List core;
    late final OpId id;
    final signature = _curve.signBip340ForAuthor(
      secretKey32: secretKey32,
      messageForAuthor: (author) {
        core = encodeUnsignedCore(
          groupId: groupId,
          causalParents: causalParents,
          hlc: hlc,
          authorXOnlyPubkeyHex: encodeLowerHex(author),
          payload: payload,
        );
        id = OpId.hash(core);
        return id.bytes.toBytes();
      },
      auxRand32: auxRand32,
    );
    return decode(
      core,
      declaredOpId: id,
      signatureHex: encodeLowerHex(signature),
    );
  }

  static SignedLedgerOp decode(
    Uint8List unsignedCoreBytes, {
    required OpId declaredOpId,
    required String signatureHex,
  }) => _decode(
    unsignedCoreBytes,
    declaredOpId: declaredOpId,
    signatureHex: signatureHex,
  );

  /// For authenticated local storage of previously verified operations only.
  /// All canonical encoding, ID, and signature-shape checks still apply.
  static SignedLedgerOp decodePreverifiedFromAuthenticatedStore(
    Uint8List unsignedCoreBytes, {
    required OpId declaredOpId,
    required String signatureHex,
  }) => _decode(
    unsignedCoreBytes,
    declaredOpId: declaredOpId,
    signatureHex: signatureHex,
    verifySignature: false,
  );

  static SignedLedgerOp _decode(
    Uint8List unsignedCoreBytes, {
    required OpId declaredOpId,
    required String signatureHex,
    bool verifySignature = true,
  }) {
    try {
      final json = _object(jsonDecode(utf8.decode(unsignedCoreBytes)));
      final author = _string(json['authorXOnlyPubkeyHex']);
      final publicKey = decodeLowerHex(author, length: 32);
      final parentIds = _array(json['causalParents'])
          .map((id) => OpId.fromHex(_string(id)))
          .toList();
      final clock = _object(json['hlc']);
      final hlc = CoarseHlc(
        _readSmall(clock['physicalUtcMinute']),
        _readSmall(clock['logical']),
      );
      final groupId = _optional(
        json['groupId'],
        (v) => GroupId.fromHex(_string(v)),
      );
      final payload = _readPayload(_object(json['payload']), hlc);
      final canonical = encodeUnsignedCore(
        groupId: groupId,
        causalParents: parentIds,
        hlc: hlc,
        authorXOnlyPubkeyHex: author,
        payload: payload,
      );
      if (!_equal(canonical, unsignedCoreBytes)) {
        throw const FormatException('Noncanonical ledger core');
      }
      if (OpId.hash(canonical) != declaredOpId) {
        throw const FormatException('Ledger op ID mismatch');
      }
      final signature = decodeLowerHex(signatureHex, length: 64);
      if (verifySignature &&
          !_curve.verifyBip340(
            xOnlyPubkey32: publicKey,
            message32: declaredOpId.bytes.toBytes(),
            signature64: signature,
          )) {
        throw const FormatException('Invalid ledger signature');
      }
      return SignedLedgerOp._(
        groupId: groupId ?? GroupId(declaredOpId.bytes),
        opId: declaredOpId,
        causalParents: parentIds,
        hlc: hlc,
        authorXOnlyPubkeyHex: author,
        payload: payload,
        signatureHex: signatureHex,
        unsignedCoreBytes: canonical,
      );
    } on FormatException {
      // Do not attach input bytes or values to validation errors.
      throw const FormatException('Invalid canonical signed ledger operation');
    } on ArgumentError {
      throw const FormatException('Invalid canonical signed ledger operation');
    }
  }
}

Uint8List _encodeJson(_Json value) => utf8.encode(jsonEncode(_sorted(value)));

Object? _sorted(Object? value) => switch (value) {
  final _Json map => {
    for (final key in map.keys.toList()..sort()) key: _sorted(map[key]),
  },
  final List<Object?> list => list.map(_sorted).toList(),
  _ => value,
};

bool _equal(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

_Json _writePayload(LedgerOpPayload payload) => switch (payload) {
  GroupCreated(
    :final genesisNonce16,
    :final accountingPolicy,
    :final defaultFiatCurrency,
    :final members,
  ) =>
    {
      'type': 'groupCreated',
      'genesisNonce16': genesisNonce16,
      'accountingPolicy': accountingPolicy.name,
      'defaultFiatCurrency': defaultFiatCurrency.code,
      'members': members.map(_writeMember).toList(),
    },
  MemberUpserted(:final member, :final aliasCommitmentHex) => {
    'type': 'memberUpserted',
    'member': _writeMember(member),
    'aliasCommitmentHex': ?aliasCommitmentHex,
  },
  ExpenseRevision() => _writeExpense(payload),
  ExpenseRateFinalized(:final expenseOpId, :final rateSnapshot) => {
    'type': 'expenseRateFinalized',
    'expenseOpId': expenseOpId.toHex(),
    'rateSnapshot': _writeRate(rateSnapshot),
  },
  SettlementRequested(
    :final requestId,
    :final creditorId,
    :final debtorId,
    :final pocket,
    :final amount,
  ) =>
    {
      'type': 'settlementRequested',
      'requestId': requestId,
      'creditorId': creditorId.value,
      'debtorId': debtorId.value,
      'pocket': _writePocket(pocket),
      'amount': Int64Wire.encode(amount),
    },
  SettlementRecorded(
    :final settlementId,
    :final payerId,
    :final payeeId,
    :final pocket,
    :final amountDischarged,
    :final paidSats,
    :final settlementRate,
    :final requestId,
    :final evidence,
  ) =>
    {
      'type': 'settlementRecorded',
      'settlementId': settlementId,
      'payerId': payerId.value,
      'payeeId': payeeId.value,
      'pocket': _writePocket(pocket),
      'amountDischarged': Int64Wire.encode(amountDischarged),
      if (paidSats != null) 'paidSats': Int64Wire.encode(paidSats),
      if (settlementRate != null) 'settlementRate': _writeRate(settlementRate),
      'requestId': ?requestId,
      if (evidence != null) 'evidence': _writeEvidence(evidence),
    },
  SettlementConfirmed(:final settlementOpId, :final acceptedEvidenceOpId) => {
    'type': 'settlementConfirmed',
    'settlementOpId': settlementOpId.toHex(),
    if (acceptedEvidenceOpId != null)
      'acceptedEvidenceOpId': acceptedEvidenceOpId.toHex(),
  },
  SettlementContested(:final settlementOpId, :final reasonCode) => {
    'type': 'settlementContested',
    'settlementOpId': settlementOpId.toHex(),
    'reasonCode': reasonCode,
  },
  SettlementWithdrawn(:final settlementOpId) => {
    'type': 'settlementWithdrawn',
    'settlementOpId': settlementOpId.toHex(),
  },
  OpVoided(:final targetOpId) => {
    'type': 'opVoided',
    'targetOpId': targetOpId.toHex(),
  },
  EvidenceRedacted(:final targetOpId, :final fieldId) => {
    'type': 'evidenceRedacted',
    'targetOpId': targetOpId.toHex(),
    'fieldId': _smallWire(fieldId.wireId),
  },
};

_Json _writeExpense(ExpenseRevision expense) => {
  ...switch (expense) {
    ExpenseAdded() => {'type': 'expenseAdded'},
    ExpenseUpdated(:final targetExpenseOpId, :final replacesOpId) => {
      'type': 'expenseUpdated',
      'targetExpenseOpId': targetExpenseOpId.toHex(),
      'replacesOpId': replacesOpId.toHex(),
    },
  },
  'kind': expense.kind.name,
  'pocket': _writePocket(expense.pocket),
  'amount': Int64Wire.encode(expense.amount),
  'payerId': expense.payerId.value,
  'participants': expense.participants.map(_writeShare).toList(),
  'occurredAtUtcMinute': _smallWire(expense.occurredAtUtcMinute),
  if (expense.category != ExpenseCategory.general)
    'category': expense.category.name,
  if (expense.t0Rate case final rate?) 't0Rate': _writeRate(rate),
  'labelCommitmentHex': ?expense.labelCommitmentHex,
  if (expense.evidence case final evidence?)
    'evidence': _writeEvidence(evidence),
};

LedgerOpPayload _readPayload(_Json json, CoarseHlc hlc) {
  final read = _Reader(json);
  return switch (json['type']) {
    'groupCreated' => GroupCreated(
      genesisNonce16: read.string('genesisNonce16'),
      accountingPolicy: _enum(
        AccountingPolicy.values,
        json['accountingPolicy'],
      ),
      defaultFiatCurrency: Currency.fromCode(
        read.string('defaultFiatCurrency'),
      ),
      members: _array(json['members'])
          .map((value) => _readMember(_object(value))),
      hlc: hlc,
    ),
    'memberUpserted' => MemberUpserted(
      member: _readMember(_object(json['member'])),
      aliasCommitmentHex: read.stringOrNull('aliasCommitmentHex'),
    ),
    'expenseAdded' || 'expenseUpdated' => _readExpense(read),
    'expenseRateFinalized' => ExpenseRateFinalized(
      expenseOpId: read.opId('expenseOpId'),
      rateSnapshot: _readRate(_object(json['rateSnapshot'])),
    ),
    'settlementRequested' => SettlementRequested(
      requestId: read.string('requestId'),
      creditorId: read.memberId('creditorId'),
      debtorId: read.memberId('debtorId'),
      pocket: read.pocket(),
      amount: read.big('amount'),
    ),
    'settlementRecorded' => SettlementRecorded(
      settlementId: read.string('settlementId'),
      payerId: read.memberId('payerId'),
      payeeId: read.memberId('payeeId'),
      pocket: read.pocket(),
      amountDischarged: read.big('amountDischarged'),
      paidSats: read.bigOrNull('paidSats'),
      settlementRate: read.rate('settlementRate'),
      requestId: read.stringOrNull('requestId'),
      evidence: read.evidence(),
    ),
    'settlementConfirmed' => SettlementConfirmed(
      settlementOpId: read.opId('settlementOpId'),
      acceptedEvidenceOpId: _optional(
        json['acceptedEvidenceOpId'],
        (value) => OpId.fromHex(_string(value)),
      ),
    ),
    'settlementContested' => SettlementContested(
      settlementOpId: read.opId('settlementOpId'),
      reasonCode: read.string('reasonCode'),
    ),
    'settlementWithdrawn' => SettlementWithdrawn(
      settlementOpId: read.opId('settlementOpId'),
    ),
    'opVoided' => OpVoided(targetOpId: read.opId('targetOpId')),
    'evidenceRedacted' => EvidenceRedacted(
      targetOpId: read.opId('targetOpId'),
      fieldId: _readField(json['fieldId']),
    ),
    _ => throw const FormatException('Unknown ledger payload type'),
  };
}

ExpenseRevision _readExpense(_Reader read) {
  final json = read.json;
  final kind = _enum(ExpenseKind.values, json['kind']);
  final pocket = read.pocket();
  final amount = read.big('amount');
  final payerId = read.memberId('payerId');
  final participants = _array(json['participants'])
      .map((value) => _readShare(_object(value)));
  final occurred = _readSmall(json['occurredAtUtcMinute']);
  final category =
      _optional(
        json['category'],
        (value) => _enum(ExpenseCategory.values, value),
      ) ??
      ExpenseCategory.general;
  final rate = read.rate('t0Rate');
  final label = read.stringOrNull('labelCommitmentHex');
  final evidence = read.evidence();
  return json['type'] == 'expenseAdded'
      ? ExpenseAdded(
          kind: kind,
          pocket: pocket,
          amount: amount,
          payerId: payerId,
          participants: participants,
          occurredAtUtcMinute: occurred,
          category: category,
          t0Rate: rate,
          labelCommitmentHex: label,
          evidence: evidence,
        )
      : ExpenseUpdated(
          targetExpenseOpId: read.opId('targetExpenseOpId'),
          replacesOpId: read.opId('replacesOpId'),
          kind: kind,
          pocket: pocket,
          amount: amount,
          payerId: payerId,
          participants: participants,
          occurredAtUtcMinute: occurred,
          category: category,
          t0Rate: rate,
          labelCommitmentHex: label,
          evidence: evidence,
        );
}

_Json _writeMember(LedgerMemberSpec member) => {
  'id': member.id.value,
  'defaultWeight': _smallWire(member.defaultWeight),
  'authorXOnlyPubkeyHex': ?member.authorXOnlyPubkeyHex,
  'claimXOnlyPubkeyHex': ?member.claimXOnlyPubkeyHex,
};

LedgerMemberSpec _readMember(_Json json) => LedgerMemberSpec(
  id: MemberId(_string(json['id'])),
  defaultWeight: _readSmall(json['defaultWeight']),
  authorXOnlyPubkeyHex: _optional(json['authorXOnlyPubkeyHex'], _string),
  claimXOnlyPubkeyHex: _optional(json['claimXOnlyPubkeyHex'], _string),
);

_Json _writeShare(ExpenseShareSpec share) => {
  'memberId': share.memberId.value,
  'weight': _smallWire(share.weight),
  if (share.exactShareOverride case final exact?)
    'exactShareOverride': Int64Wire.encode(exact),
};

ExpenseShareSpec _readShare(_Json json) => ExpenseShareSpec(
  memberId: MemberId(_string(json['memberId'])),
  weight: _readSmall(json['weight']),
  exactShareOverride: _optional(json['exactShareOverride'], _readBig),
);

_Json _writePocket(Pocket pocket) => {
  'currency': pocket.currency.code,
  'decimals': _smallWire(pocket.decimals),
};

Pocket _readPocket(_Json json) {
  final currency = Currency.fromCode(_string(json['currency']));
  final pocket = currency == Currency.sats
      ? Pocket.sats
      : Pocket.fiat(currency);
  if (pocket.decimals != _readSmall(json['decimals'])) {
    throw const FormatException('Unsupported persisted currency scale');
  }
  return pocket;
}

_Json _writeRate(RateSnapshot rate) => {
  'btcUsdLeg': _writeLeg(rate.btcUsdLeg),
  'forexLeg': _writeLeg(rate.forexLeg),
  'observedAtUtcMinute': _dateWire(rate.observedAtUtc),
  'finality': rate.finality.name,
};

_Json _writeLeg(RateLeg leg) {
  if (!_isToken(leg.source)) throw const FormatException('Invalid rate source');
  return {
    'pair': leg.pair,
    'rate': leg.rate.toString(),
    'source': leg.source,
    'observedAtUtcMinute': _dateWire(leg.observedAtUtc),
  };
}

RateSnapshot _readRate(_Json json) => RateSnapshot(
  btcUsdLeg: _readLeg(_object(json['btcUsdLeg'])),
  forexLeg: _readLeg(_object(json['forexLeg'])),
  observedAtUtc: _readDate(json['observedAtUtcMinute']),
  finality: _enum(RateFinality.values, json['finality']),
);

final _decimal = RegExp(r'^(?:0|[1-9][0-9]*)(?:\.[0-9]+)?$');

RateLeg _readLeg(_Json json) {
  final rate = _string(json['rate']);
  if (rate.length > 96 || _decimal.firstMatch(rate)?.end != rate.length) {
    throw const FormatException('Invalid rate decimal');
  }
  return RateLeg(
    pair: _string(json['pair']),
    rate: Decimal.parse(rate),
    source: _string(json['source']),
    observedAtUtc: _readDate(json['observedAtUtcMinute']),
  );
}

_Json _writeEvidence(WirePaymentEvidence evidence) => switch (evidence) {
  WireLightningEvidence(
    :final paymentHash,
    :final preimage,
    :final amountMsat,
    :final payeePubkeyHex,
  ) =>
    {
      'type': 'lightning',
      'paymentHash': paymentHash,
      'preimage': ?preimage,
      'payeePubkeyHex': ?payeePubkeyHex,
      if (amountMsat != null) 'amountMsat': Int64Wire.encode(amountMsat),
    },
  CommittedRefEvidence(
    :final fieldId,
    :final network,
    :final vout,
    :final commitmentHex,
  ) =>
    {
      'type': 'committedRef',
      'fieldId': _smallWire(fieldId.wireId),
      'commitmentHex': commitmentHex,
      if (network != null) 'network': network.name,
      if (vout != null) 'vout': _smallWire(vout),
    },
};

WirePaymentEvidence _readEvidence(_Json json) {
  final read = _Reader(json);
  return switch (json['type']) {
    'lightning' => WireLightningEvidence(
      paymentHash: read.string('paymentHash'),
      preimage: read.stringOrNull('preimage'),
      amountMsat: read.bigOrNull('amountMsat'),
      payeePubkeyHex: read.stringOrNull('payeePubkeyHex'),
    ),
    'committedRef' => CommittedRefEvidence(
      fieldId: _readField(json['fieldId']),
      commitmentHex: read.string('commitmentHex'),
      network: _optional(
        json['network'],
        (v) => _enum(BitcoinNetwork.values, v),
      ),
      vout: _optional(json['vout'], _readSmall),
    ),
    _ => throw const FormatException('Invalid wire evidence'),
  };
}

CommitmentFieldId _readField(Object? value) {
  final id = _readSmall(value);
  return CommitmentFieldId.values.firstWhere(
    (field) => field.wireId == id,
    orElse: () => throw const FormatException('Unknown commitment field'),
  );
}

final class _Reader {
  const _Reader(this.json);
  final _Json json;
  String string(String key) => _string(json[key]);
  String? stringOrNull(String key) => _optional(json[key], _string);
  BigInt big(String key) => _readBig(json[key]);
  BigInt? bigOrNull(String key) => _optional(json[key], _readBig);
  OpId opId(String key) => OpId.fromHex(string(key));
  MemberId memberId(String key) => MemberId(string(key));
  Pocket pocket() => _readPocket(_object(json['pocket']));
  RateSnapshot? rate(String key) =>
      _optional(json[key], (v) => _readRate(_object(v)));
  WirePaymentEvidence? evidence() =>
      _optional(json['evidence'], (v) => _readEvidence(_object(v)));
}

T? _optional<T>(Object? value, T Function(Object?) read) =>
    value == null ? null : read(value);
T _enum<T extends Enum>(List<T> values, Object? value) => values.firstWhere(
  (item) => item.name == value,
  orElse: () => throw const FormatException('Invalid ledger enum'),
);
_Json _object(Object? value) => value is _Json
    ? value
    : throw const FormatException('Expected JSON object');
List<Object?> _array(Object? value) => value is List<Object?>
    ? value
    : throw const FormatException('Expected JSON array');
String _string(Object? value) => value is String
    ? value
    : throw const FormatException('Expected JSON string');
BigInt _readBig(Object? value) => Int64Wire.parse(_string(value));
final _maxSafe = BigInt.from(9007199254740991);
int _readSmall(Object? value) {
  final big = _readBig(value);
  if (big.abs() > _maxSafe) {
    throw const FormatException('Expected exact integer');
  }
  return big.toInt();
}

String _smallWire(int value) => Int64Wire.encode(Int64Wire.fromInt(value));
String _dateWire(DateTime date) => _smallWire(CoarseHlc.utcMinute(date));
DateTime _readDate(Object? minutes) {
  final value = _readSmall(minutes);
  if (value.abs() > 144000000000) {
    throw const FormatException('Invalid UTC minute');
  }
  return DateTime.fromMillisecondsSinceEpoch(value * 60000, isUtc: true);
}
