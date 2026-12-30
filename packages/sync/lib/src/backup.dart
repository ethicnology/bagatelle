import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';
import 'package:webcrypto/webcrypto.dart';

import 'backup_worker_inline.dart'
    if (dart.library.io) 'backup_worker_native.dart';
import 'envelope.dart';
import 'payloads.dart';

final class BagatelleBackupSnapshot {
  const BagatelleBackupSnapshot(this.bytes, this.frontier);
  final Uint8List bytes;
  final String frontier;
}

final class BagatelleBackupCodec {
  BagatelleBackupCodec(Uint8List groupSecret32)
    : _envelopes = EnvelopeCodec(groupSecret32);

  final EnvelopeCodec _envelopes;
  static final _magic = utf8.encode('bagatelle-backup-v1');
  static const _maxBackupBytes = 32 * 1024 * 1024;

  Future<BagatelleBackupSnapshot> export(
    GroupLedgerStore ledger,
    GroupId groupId,
  ) async {
    final local = await ledger.readLocalGroup(groupId);
    final ops = (await ledger.readOps(groupId)).map((row) => row.entry);
    final body = backupBody(groupId, local, ops);
    if (body.length > _maxBackupBytes) {
      throw ArgumentError('Backup exceeds its size budget');
    }
    final frontier = Bytes32.sha256(body).toHex();
    final exportId = Uint8List(16);
    fillRandomBytes(exportId);
    const maxBody = EnvelopeCodec.maxBodyBytes;
    final count = (body.length + maxBody - 1) ~/ maxBody;
    final result = BytesBuilder(copy: false)
      ..add(_magic)
      ..add(exportId)
      ..add(_u32(count));
    try {
      for (var i = 0; i < count; i++) {
        final frame = await _envelopes.sealBackupFrame(
          Uint8List.sublistView(
            body,
            i * maxBody,
            min((i + 1) * maxBody, body.length),
          ),
          exportId: exportId,
          index: i,
          count: count,
        );
        result
          ..add(_u32(frame.length))
          ..add(frame);
      }
      return BagatelleBackupSnapshot(result.takeBytes(), frontier);
    } finally {
      body.fillRange(0, body.length, 0);
    }
  }

  Future<void> importAndMerge(
    Uint8List bytes, {
    required GroupId groupId,
    required GroupLedgerStore ledger,
  }) async {
    final decoded = await _decode(bytes, groupId);
    final incoming = decoded.group;
    if (incoming == null) {
      await ledger.merge(decoded.entries);
      return;
    }
    await ledger.mergeWithLocalGroup(
      decoded.entries,
      groupId,
      (existing) => existing == null
          ? incoming
          : LocalLedgerGroup(
              groupId: groupId,
              localTitle: existing.localTitle,
              charterJson: _mergeJson(
                incoming.charterJson,
                existing.charterJson,
              ),
              localPrivateRefsJson: _mergeJson(
                incoming.localPrivateRefsJson,
                existing.localPrivateRefsJson,
              ),
              createdAtUtcMinute: existing.createdAtUtcMinute,
            ),
    );
  }

  Future<({LocalLedgerGroup? group, List<LedgerOpEntry> entries})> _decode(
    Uint8List bytes,
    GroupId groupId,
  ) async {
    try {
      const maxBody = EnvelopeCodec.maxBodyBytes;
      if (bytes.length > _maxBackupBytes * 2) throw const SyncAuthException();
      for (var i = 0; i < _magic.length; i++) {
        if (bytes[i] != _magic[i]) throw const SyncAuthException();
      }
      final exportId = bytes.sublist(_magic.length, _magic.length + 16);
      final data = ByteData.sublistView(bytes);
      var offset = _magic.length + 16;
      final count = data.getUint32(offset);
      offset += 4;
      if (count < 1 || count > (_maxBackupBytes + maxBody - 1) ~/ maxBody) {
        throw const SyncAuthException();
      }
      final output = BytesBuilder(copy: false);
      for (var i = 0; i < count; i++) {
        final length = data.getUint32(offset);
        offset += 4;
        final frame = await _envelopes.openBackupFrame(
          Uint8List.sublistView(bytes, offset, offset + length),
          exportId: exportId,
          index: i,
          count: count,
        );
        if (i < count - 1 && frame.body.length != maxBody) {
          throw const SyncAuthException();
        }
        output.add(frame.body);
        offset += length;
      }
      if (offset != bytes.length || output.length > _maxBackupBytes) {
        throw const SyncAuthException();
      }
      final plain = output.takeBytes();
      try {
        return await runBackupDecode(() => _decodeBackupBody(plain, groupId));
      } finally {
        plain.fillRange(0, plain.length, 0);
      }
    } on Object {
      throw const SyncAuthException();
    }
  }
}

({LocalLedgerGroup? group, List<LedgerOpEntry> entries}) _decodeBackupBody(
  Uint8List plain,
  GroupId groupId,
) {
  try {
    if (decodeJson(plain)
        case [final String group, final Object? local, final List<Object?> ops]
        when GroupId.fromHex(group) == groupId) {
      return (
        group: switch (local) {
          null => null,
          [
            final String title,
            final String charter,
            final String refs,
            final int time,
          ] =>
            LocalLedgerGroup(
              groupId: groupId,
              localTitle: _normalizeTitle(title),
              charterJson: _normalizeCharter(charter),
              localPrivateRefsJson: _normalizeReferences(refs),
              createdAtUtcMinute: time,
            ),
          _ => throw const SyncAuthException(),
        },
        entries: ops
            .map((item) => LedgerWireCodec.decodeEntry(item, groupId))
            .toList(),
      );
    }
    throw const SyncAuthException();
  } finally {
    // The native worker owns a separate copy of the plaintext.
    plain.fillRange(0, plain.length, 0);
  }
}

Uint8List backupBody(
  GroupId groupId,
  LocalLedgerGroup? group,
  Iterable<LedgerOpEntry> entries,
) => jsonBytes([
  groupId.toHex(),
  if (group == null)
    null
  else
    [
      group.localTitle,
      group.charterJson,
      group.localPrivateRefsJson,
      group.createdAtUtcMinute,
    ],
  entries.map(LedgerWireCodec.encodeEntry).toList(),
]);

String _mergeJson(String incoming, String local) => jsonEncode({
  ...(jsonDecode(incoming) as JsonObject),
  ...(jsonDecode(local) as JsonObject),
});

String _normalizeTitle(String raw) {
  final title = raw.trim();
  if (title.isEmpty) throw const FormatException('Empty group title');
  return title;
}

String _normalizeCharter(String raw) {
  final charter = jsonDecode(raw) as JsonObject;
  if (charter.containsKey('members')) {
    final members = charter['members'];
    if (members is! List<Object?>) {
      throw const FormatException('Invalid charter members');
    }
    final seen = <MemberId>{};
    for (final member in members) {
      if (member case [final String id, final int weight, final String? _]
          when weight > 0 && seen.add(MemberId(id))) {
        continue;
      }
      throw const FormatException('Invalid charter member');
    }
  }
  return jsonEncode(charter);
}

String _normalizeReferences(String raw) {
  final references = jsonDecode(raw) as JsonObject;
  if (references.values.any((value) => value is! String)) {
    throw const FormatException('Invalid private references');
  }
  return jsonEncode(references);
}

Uint8List _u32(int value) =>
    (ByteData(4)..setUint32(0, value)).buffer.asUint8List();
