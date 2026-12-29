import 'dart:convert';
import 'dart:typed_data';

import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';

import 'backup_worker_inline.dart'
    if (dart.library.io) 'backup_worker_native.dart';
import 'envelope.dart';

typedef JsonObject = Map<String, Object?>;

Object? decodeJson(Uint8List bytes) => jsonDecode(utf8.decode(bytes));
Uint8List jsonBytes(Object? json) => utf8.encode(jsonEncode(json));

Uint8List decodeVariableBase64Url(String value) {
  final bytes = base64Url.decode(base64Url.normalize(value));
  if (encodeBase64Url(bytes) != value) {
    throw const FormatException('Invalid base64url encoding');
  }
  return bytes;
}

final class ChunkRef {
  ChunkRef({
    required this.chunkDTag,
    required this.fullEnvelopeSha256Hex,
    required this.opIdsCount,
  }) {
    if (!chunkDTag.startsWith('chunk:') || opIdsCount < 1) {
      throw const FormatException('Invalid chunk reference');
    }
    decodeLowerHex(chunkDTag.substring(6), length: 16);
    decodeLowerHex(fullEnvelopeSha256Hex, length: 32);
  }

  factory ChunkRef.fromJson(Object? value) => switch (value) {
    [final String d, final String digest, final int count] => ChunkRef(
      chunkDTag: d,
      fullEnvelopeSha256Hex: digest,
      opIdsCount: count,
    ),
    _ => throw const FormatException('Invalid chunk reference'),
  };

  final String chunkDTag;
  final String fullEnvelopeSha256Hex;
  final int opIdsCount;

  List<Object> toJson() => [chunkDTag, fullEnvelopeSha256Hex, opIdsCount];
}

/// The containing Nostr event supplies the writer pubkey and the authenticated
/// envelope header supplies the sequence. All chunk refs belong to that writer.
final class SyncManifest {
  /// Outbound writers select at most this many active peers. Readers still
  /// accept older manifests emitted before writers enforced the bound.
  static const maxAcknowledgements = 64;

  SyncManifest({
    required this.groupId,
    required Iterable<ChunkRef> chunks,
    Map<String, String> acknowledgements = const {},
  }) : chunks = List.unmodifiable(chunks),
       acknowledgements = Map.unmodifiable(acknowledgements) {
    if (this.chunks.map((chunk) => chunk.chunkDTag).toSet().length !=
        this.chunks.length) {
      throw const FormatException('Duplicate chunk reference');
    }
    for (final entry in this.acknowledgements.entries) {
      decodeLowerHex(entry.key, length: 32);
      decodeLowerHex(entry.value, length: 32);
    }
  }

  factory SyncManifest.decode(Uint8List bytes) => switch (decodeJson(bytes)) {
    [
      final String group,
      final List<Object?> refs,
      final Map<String, Object?> acks,
    ] =>
      SyncManifest(
        groupId: GroupId.fromHex(group),
        chunks: refs.map(ChunkRef.fromJson),
        acknowledgements: {
          for (final entry in acks.entries) entry.key: entry.value as String,
        },
      ),
    _ => throw const FormatException('Invalid manifest'),
  };

  final GroupId groupId;
  final List<ChunkRef> chunks;
  final Map<String, String> acknowledgements;

  /// Acknowledges this exact set of immutable references, not merely the
  /// presence of a manifest. An ACK-only refresh keeps the same frontier.
  String get frontier =>
      Bytes32.sha256(jsonBytes(chunks.map((chunk) => chunk.toJson()).toList()))
          .toHex();

  Uint8List encode() => jsonBytes([
    groupId.toHex(),
    chunks.map((chunk) => chunk.toJson()).toList(),
    {
      for (final pubkey in acknowledgements.keys.toList()..sort())
        pubkey: acknowledgements[pubkey],
    },
  ]);
}

final class EncodedChunkBody {
  const EncodedChunkBody(this.bytes, this.opIdsCount);
  final Uint8List bytes;
  final int opIdsCount;
}

abstract final class LedgerWireCodec {
  static List<LedgerOpEntry> orderedSnapshot(Iterable<LedgerOpEntry> entries) =>
      entries.toList()..sort((a, b) => a.op.opId.compareTo(b.op.opId));

  /// Accounts for each UTF-8 byte, including the array delimiters and commas.
  static List<EncodedChunkBody> splitChunks(Iterable<LedgerOpEntry> entries) {
    final chunks = <EncodedChunkBody>[];
    var data = BytesBuilder(copy: false)..addByte(91);
    var count = 0;
    for (final entry in entries) {
      final bytes = jsonBytes(encodeEntry(entry));
      if (bytes.length + 2 > EnvelopeCodec.maxBodyBytes) {
        throw ArgumentError('A ledger operation cannot fit in a chunk');
      }
      if (data.length + bytes.length + (count == 0 ? 1 : 2) >
          EnvelopeCodec.maxBodyBytes) {
        data.addByte(93);
        chunks.add(EncodedChunkBody(data.takeBytes(), count));
        data = BytesBuilder(copy: false)..addByte(91);
        count = 0;
      }
      if (count++ > 0) data.addByte(44);
      data.add(bytes);
    }
    if (count > 0) {
      data.addByte(93);
      chunks.add(EncodedChunkBody(data.takeBytes(), count));
    }
    return List.unmodifiable(chunks);
  }

  static List<LedgerOpEntry> decodeChunk(
    Uint8List body, {
    required GroupId groupId,
    required int opIdsCount,
    Map<OpId, SignedLedgerOp> knownOps = const {},
  }) {
    final data = _chunkRows(body, opIdsCount);
    return _verifyChunk(data, groupId, knownOps);
  }

  /// Verify the received batch off the native UI isolate, passing only cache
  /// candidates for this chunk rather than copying the group's whole journal.
  static Future<List<LedgerOpEntry>> decodeChunkAsync(
    Uint8List body, {
    required GroupId groupId,
    required int opIdsCount,
    Map<OpId, SignedLedgerOp> knownOps = const {},
  }) {
    final data = _chunkRows(body, opIdsCount);
    final candidates = <OpId, SignedLedgerOp>{};
    if (knownOps.isNotEmpty) {
      for (final row in data) {
        if (row case [final String hex, ...]) {
          final id = OpId.fromHex(hex);
          if (knownOps[id] case final known?) candidates[id] = known;
        }
      }
    }
    return runBackupDecode(() => _verifyChunk(data, groupId, candidates));
  }

  static List<Object?> _chunkRows(Uint8List body, int opIdsCount) {
    final data = decodeJson(body);
    if (data is! List<Object?> || data.length != opIdsCount) {
      throw const FormatException('Chunk count mismatch');
    }
    return data;
  }

  static List<LedgerOpEntry> _verifyChunk(
    List<Object?> data,
    GroupId groupId,
    Map<OpId, SignedLedgerOp> knownOps,
  ) {
    final entries = data
        .map((item) => decodeEntry(item, groupId, knownOps: knownOps))
        .toList();
    if (entries.map((e) => e.op.opId).toSet().length != entries.length) {
      throw const FormatException('Duplicate operation in chunk');
    }
    return entries;
  }

  static List<Object> encodeEntry(
    LedgerOpEntry entry, {
    bool includeOpenings = true,
  }) {
    final fields = <String, Object>{
      if (includeOpenings)
        for (final field in CommitmentFieldId.values)
          if (entry.openings[field] case final opening?
              when FieldOpening.isAllowedValue(opening.value))
            field.wireId.toString(): [
              encodeLowerHex(opening.salt32),
              opening.value,
            ],
    };
    return [
      entry.op.opId.toHex(),
      encodeBase64Url(LedgerOpCodec.encode(entry.op)),
      entry.op.signatureHex,
      if (fields.isNotEmpty) fields,
    ];
  }

  static LedgerOpEntry decodeEntry(
    Object? value,
    GroupId group, {
    bool allowOpenings = true,
    Map<OpId, SignedLedgerOp> knownOps = const {},
  }) {
    if (value is! List<Object?> ||
        (value.length != 3 && (value.length != 4 || !allowOpenings))) {
      throw const FormatException('Invalid wire operation');
    }
    final id = OpId.fromHex(value[0] as String);
    final core = value[1] as String;
    final signature = value[2] as String;
    final known = knownOps[id];
    // IDs alone are not proof of verification. Only reuse a verified local
    // core for the exact canonical wire bytes and signature already stored.
    final op =
        known != null &&
            known.opId == id &&
            known.signatureHex == signature &&
            encodeBase64Url(known.unsignedCoreBytes) == core
        ? known
        : LedgerOpCodec.decode(
            decodeVariableBase64Url(core),
            declaredOpId: id,
            signatureHex: signature,
          );
    if (op.groupId != group) throw const FormatException('Wrong group');
    final openings = <CommitmentFieldId, FieldOpening>{};
    final fields = value.length == 4 ? value[3] : null;
    if (fields is JsonObject) {
      for (final field in CommitmentFieldId.values) {
        if (fields[field.wireId.toString()] case [
          final String salt,
          final String value,
        ]) {
          try {
            openings[field] = FieldOpening(
              fieldId: field,
              salt32: decodeLowerHex(salt, length: 32),
              value: value,
            );
          } on FormatException {
            // Invalid openings do not invalidate a signed core.
          }
        }
      }
    }
    return LedgerOpEntry(op, openings: openings);
  }
}
