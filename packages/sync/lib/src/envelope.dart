import 'dart:convert';
import 'dart:typed_data';

import 'package:primitives/primitives.dart';
import 'package:webcrypto/webcrypto.dart';

const envelopeVersion = 'bagatelle-envelope-v1';
const envelopeAlgorithm = 'hkdf-sha256+aes-256-gcm-v1';
const historyKind = 30078;
const liveKind = 24242;
const manifestDTag = 'manifest';
const _backupDomain = 'bagatelle.backup.v1';
final _magic = utf8.encode(envelopeVersion);
final _keyDomain = utf8.encode('bagatelle.aead.v1');

enum SyncPayloadType {
  chunk('chunk.v1', 1),
  manifest('manifest.v1', 2),
  live('live.v1', 3),
  backup('backup.v1', 4);

  const SyncPayloadType(this.wireName, this.byte);
  final String wireName;
  final int byte;
}

final class SyncAuthException implements Exception {
  const SyncAuthException();
  @override
  String toString() => 'Sync authentication failed';
}

/// Byte length framing uses unsigned 32-bit big-endian lengths. Text is UTF-8;
/// kind and sequence are unsigned 32-bit big-endian values. An absent slot is
/// framed as the empty string, which is not a permitted present d or sequence.
Uint8List lengthPrefixedAAD({
  required SyncPayloadType payloadType,
  required String outerPubkeyHex,
  required int kind,
  String? dTag,
  int? manifestSeq,
}) => _frame([
  _magic,
  utf8.encode(envelopeAlgorithm),
  utf8.encode(payloadType.wireName),
  utf8.encode(outerPubkeyHex),
  _u32(kind),
  if (dTag == null) const [] else utf8.encode(dTag),
  if (manifestSeq == null) const [] else _u32(manifestSeq),
]);

String chunkDTagFor(List<int> salt16, List<int> iv12) {
  if (salt16.length != 16 || iv12.length != 12) {
    throw ArgumentError('Invalid envelope nonce lengths');
  }
  return 'chunk:${Bytes32.sha256([...salt16, ...iv12]).toHex().substring(0, 32)}';
}

final class SealedChunk {
  const SealedChunk(this.dTag, this.envelope);
  final String dTag;
  final Uint8List envelope;
  String get envelopeSha256Hex => Bytes32.sha256(envelope).toHex();
}

final class OpenedEnvelope {
  const OpenedEnvelope(this.body, this.bucketSize, this.manifestSeq);
  final Uint8List body;
  final int bucketSize;
  final int? manifestSeq;
}

final class EnvelopeCodec {
  EnvelopeCodec(Uint8List groupSecret32)
    : _secret = Uint8List.fromList(groupSecret32) {
    if (_secret.length != 32) throw ArgumentError('Expected a 32-byte secret');
  }

  static const bucketSizes = [4096, 16384, 24576];
  static const maxBodyBytes = 24576 - 5;
  final Uint8List _secret;

  Future<SealedChunk> sealChunk(
    Uint8List body, {
    required String outerPubkeyHex,
  }) async {
    final nonce = _Nonce.fresh();
    final dTag = chunkDTagFor(nonce.salt, nonce.iv);
    decodeLowerHex(outerPubkeyHex, length: 32);
    final bytes = await _seal(
      body,
      SyncPayloadType.chunk,
      nonce,
      lengthPrefixedAAD(
        payloadType: SyncPayloadType.chunk,
        outerPubkeyHex: outerPubkeyHex,
        kind: historyKind,
        dTag: dTag,
      ),
    );
    return SealedChunk(dTag, bytes);
  }

  Future<Uint8List> sealManifest(
    Uint8List body, {
    required String outerPubkeyHex,
    required int manifestSeq,
  }) {
    decodeLowerHex(outerPubkeyHex, length: 32);
    if (manifestSeq < 1) throw ArgumentError('Invalid manifest sequence');
    return _seal(
      body,
      SyncPayloadType.manifest,
      _Nonce.fresh(),
      lengthPrefixedAAD(
        payloadType: SyncPayloadType.manifest,
        outerPubkeyHex: outerPubkeyHex,
        kind: historyKind,
        dTag: manifestDTag,
        manifestSeq: manifestSeq,
      ),
      sequence: manifestSeq,
    );
  }

  Future<Uint8List> sealLive(Uint8List body, {required String outerPubkeyHex}) {
    decodeLowerHex(outerPubkeyHex, length: 32);
    return _seal(
      body,
      SyncPayloadType.live,
      _Nonce.fresh(),
      lengthPrefixedAAD(
        payloadType: SyncPayloadType.live,
        outerPubkeyHex: outerPubkeyHex,
        kind: liveKind,
      ),
    );
  }

  Future<OpenedEnvelope> open(
    Uint8List envelope, {
    required SyncPayloadType expectedType,
    required String outerPubkeyHex,
    required int kind,
    String? dTag,
    String? expectedChunkHashHex,
  }) async {
    try {
      decodeLowerHex(outerPubkeyHex, length: 32);
      final header = _Header.parse(
        envelope,
        hasSequence: expectedType == SyncPayloadType.manifest,
      );
      final valid = switch (expectedType) {
        SyncPayloadType.chunk =>
          kind == historyKind &&
              dTag == chunkDTagFor(header.nonce.salt, header.nonce.iv) &&
              expectedChunkHashHex == Bytes32.sha256(envelope).toHex(),
        SyncPayloadType.manifest => kind == historyKind && dTag == manifestDTag,
        SyncPayloadType.live => kind == liveKind && dTag == null,
        SyncPayloadType.backup => false,
      };
      if (!valid) throw const SyncAuthException();
      return await _open(
        envelope,
        header,
        expectedType,
        lengthPrefixedAAD(
          payloadType: expectedType,
          outerPubkeyHex: outerPubkeyHex,
          kind: kind,
          dTag: dTag,
          manifestSeq: header.sequence,
        ),
      );
    } on Object {
      throw const SyncAuthException();
    }
  }

  Future<Uint8List> sealBackupFrame(
    Uint8List body, {
    required Uint8List exportId,
    required int index,
    required int count,
  }) => _seal(
    body,
    SyncPayloadType.backup,
    _Nonce.fresh(),
    _backupAAD(exportId, index, count),
  );

  Future<OpenedEnvelope> openBackupFrame(
    Uint8List envelope, {
    required Uint8List exportId,
    required int index,
    required int count,
  }) async {
    try {
      return await _open(
        envelope,
        _Header.parse(envelope, hasSequence: false),
        SyncPayloadType.backup,
        _backupAAD(exportId, index, count),
      );
    } on Object {
      throw const SyncAuthException();
    }
  }

  Future<AesGcmSecretKey> _key(_Nonce nonce, Uint8List aad) async {
    final hkdf = await HkdfSecretKey.importRawKey(_secret);
    final bytes = await hkdf.deriveBits(
      256,
      Hash.sha256,
      nonce.salt,
      Uint8List.fromList([..._keyDomain, ...aad]),
    );
    try {
      return await AesGcmSecretKey.importRawKey(bytes);
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }

  Future<Uint8List> _seal(
    Uint8List body,
    SyncPayloadType type,
    _Nonce nonce,
    Uint8List aad, {
    int? sequence,
  }) async {
    final bucket = _bucket(type, body.length);
    final plaintext = Uint8List(bucket)
      ..[0] = type.byte
      ..setRange(1, 5, _u32(body.length))
      ..setRange(5, 5 + body.length, body);
    try {
      final aes = await _key(nonce, aad);
      final ciphertext = await aes.encryptBytes(
        plaintext,
        nonce.iv,
        additionalData: aad,
        tagLength: 128,
      );
      return (BytesBuilder(copy: false)
            ..add(_magic)
            ..add(nonce.salt)
            ..add(nonce.iv)
            ..add(sequence == null ? const [] : _u32(sequence))
            ..add(ciphertext))
          .takeBytes();
    } finally {
      plaintext.fillRange(0, plaintext.length, 0);
    }
  }

  Future<OpenedEnvelope> _open(
    Uint8List envelope,
    _Header header,
    SyncPayloadType type,
    Uint8List aad,
  ) async {
    final bucket = envelope.length - header.offset - 16;
    if (!bucketSizes.contains(bucket) ||
        (type == SyncPayloadType.live && bucket != bucketSizes.first)) {
      throw const SyncAuthException();
    }
    final aes = await _key(header.nonce, aad);
    final plain = await aes.decryptBytes(
      Uint8List.sublistView(envelope, header.offset),
      header.nonce.iv,
      additionalData: aad,
      tagLength: 128,
    );
    try {
      final length = ByteData.sublistView(plain).getUint32(1);
      if (plain[0] != type.byte ||
          length > plain.length - 5 ||
          _bucket(type, length) != bucket ||
          plain.skip(5 + length).any((byte) => byte != 0)) {
        throw const SyncAuthException();
      }
      return OpenedEnvelope(
        plain.sublist(5, 5 + length),
        bucket,
        header.sequence,
      );
    } finally {
      plain.fillRange(0, plain.length, 0);
    }
  }
}

int _bucket(SyncPayloadType type, int length) {
  final sizes = type == SyncPayloadType.live
      ? const [4096]
      : EnvelopeCodec.bucketSizes;
  return sizes.firstWhere(
    (size) => length <= size - 5,
    orElse: () => throw ArgumentError('Payload exceeds its padding budget'),
  );
}

Uint8List _backupAAD(Uint8List id, int index, int count) {
  if (id.length != 16 || index < 0 || index >= count) {
    throw ArgumentError('Invalid backup frame');
  }
  return _frame([
    _magic,
    utf8.encode(envelopeAlgorithm),
    utf8.encode(SyncPayloadType.backup.wireName),
    utf8.encode(_backupDomain),
    id,
    _u32(index),
    _u32(count),
  ]);
}

Uint8List _frame(List<List<int>> values) {
  final out = BytesBuilder(copy: false);
  for (final value in values) {
    out
      ..add(_u32(value.length))
      ..add(value);
  }
  return out.takeBytes();
}

Uint8List _u32(int value) {
  if (value < 0 || value > 0xffffffff) throw ArgumentError('Invalid u32');
  return (ByteData(4)..setUint32(0, value)).buffer.asUint8List();
}

final class _Nonce {
  const _Nonce(this.salt, this.iv);
  factory _Nonce.fresh() {
    final salt = Uint8List(16);
    final iv = Uint8List(12);
    fillRandomBytes(salt);
    fillRandomBytes(iv);
    return _Nonce(salt, iv);
  }
  final Uint8List salt;
  final Uint8List iv;
}

final class _Header {
  const _Header(this.nonce, this.offset, this.sequence);
  factory _Header.parse(Uint8List bytes, {required bool hasSequence}) {
    final start = _magic.length;
    final base = start + 28;
    final offset = base + (hasSequence ? 4 : 0);
    if (bytes.length < offset + 4096 + 16 ||
        bytes.length > offset + 24576 + 16) {
      throw const SyncAuthException();
    }
    for (var i = 0; i < start; i++) {
      if (_magic[i] != bytes[i]) throw const SyncAuthException();
    }
    final sequence = hasSequence
        ? ByteData.sublistView(bytes).getUint32(base)
        : null;
    if (sequence == 0) throw const SyncAuthException();
    return _Header(
      _Nonce(bytes.sublist(start, start + 16), bytes.sublist(start + 16, base)),
      offset,
      sequence,
    );
  }
  final _Nonce nonce;
  final int offset;
  final int? sequence;
}
