import 'dart:convert';
import 'dart:typed_data';

import 'base45.dart';
import 'envelope.dart';
import 'merkle.dart';

const envelopeTextPrefix = 'CQR1:';

const _magic = [0x43, 0x51];
const _version = 1;
const _maxU32 = 0xffffffff;

/// Longer than any valid envelope.
const _maxEnvelopeBytes = 72000;

/// Throws [ArgumentError] if a field doesn't fit the format, for example a
/// title of more than 255 bytes.
Uint8List encodeEnvelope(Envelope envelope) {
  final out = _Writer()..bytes(unsignedBytes(envelope));
  switch (envelope) {
    case PlainEnvelope():
      break;
    case SignedEnvelope(:final algorithm, :final signature) ||
        BatchSignatureEnvelope(:final algorithm, :final signature) ||
        IdentityEnvelope(:final algorithm, :final signature):
      out.bytes(signature, algorithm.signatureBytes);
    case BatchItemEnvelope(:final index, :final count, :final proof):
      if (proof.length != merkleProofLength(index, count)) {
        throw ArgumentError('Wrong proof length');
      }
      out.u8(proof.length);
      for (final hash in proof) {
        out.bytes(hash, 32);
      }
  }
  return out.take();
}

/// The part of the envelope that its signature covers. For an item of a batch:
/// the part that goes in the hash tree.
Uint8List unsignedBytes(Envelope envelope) {
  final out = _Writer()
    ..bytes(_magic)
    ..u8(_version);
  switch (envelope) {
    case PlainEnvelope():
      out
        ..u8(0)
        ..text16(envelope.content);
    case SignedEnvelope():
      out
        ..u8(1)
        ..u8(envelope.algorithm.id)
        ..bytes(envelope.keyId, 16)
        ..claims(envelope.claims);
    case BatchItemEnvelope():
      _checkPlace(envelope.index, envelope.count);
      out
        ..u8(2)
        ..u8(envelope.algorithm.id)
        ..bytes(envelope.keyId, 16)
        ..bytes(envelope.batchId, 16)
        ..bytes(envelope.salt, 16)
        ..u32(envelope.index)
        ..u32(envelope.count)
        ..claims(envelope.claims);
    case BatchSignatureEnvelope():
      _checkPlace(0, envelope.count);
      out
        ..u8(3)
        ..u8(envelope.algorithm.id)
        ..bytes(envelope.keyId, 16)
        ..bytes(envelope.batchId, 16)
        ..u32(envelope.count)
        ..bytes(envelope.root, 32)
        ..text8(envelope.name)
        ..time(envelope.issuedAt);
    case IdentityEnvelope():
      out
        ..u8(4)
        ..u8(envelope.algorithm.id)
        ..bytes(envelope.publicKey, envelope.algorithm.publicKeyBytes)
        ..text8(envelope.name);
  }
  return out.take();
}

void _checkPlace(int index, int count) {
  if (index < 0 || index >= count) throw ArgumentError('Wrong place in batch');
}

/// Reads an envelope from an unknown source. Throws [FormatException] for
/// anything that [encodeEnvelope] would not have written.
Envelope decodeEnvelope(Uint8List bytes) {
  if (bytes.length > _maxEnvelopeBytes) {
    throw const FormatException('Too long');
  }
  final input = _Reader(bytes);
  if (input.u8() != _magic[0] || input.u8() != _magic[1]) {
    throw const FormatException('Not a code of this app');
  }
  if (input.u8() != _version) throw const FormatException('Unknown version');
  final envelope = switch (input.u8()) {
    0 => PlainEnvelope(input.text16()),
    1 => _signed(input),
    2 => _batchItem(input),
    3 => _batchSignature(input),
    4 => _identity(input),
    _ => throw const FormatException('Unknown kind'),
  };
  input.end();
  return envelope;
}

SignedEnvelope _signed(_Reader input) {
  final algorithm = input.algorithm();
  return SignedEnvelope(
    algorithm: algorithm,
    keyId: input.bytes(16),
    claims: input.claims(),
    signature: input.bytes(algorithm.signatureBytes),
  );
}

BatchItemEnvelope _batchItem(_Reader input) {
  final algorithm = input.algorithm();
  final keyId = input.bytes(16);
  final batchId = input.bytes(16);
  final salt = input.bytes(16);
  final index = input.u32();
  final count = input.u32();
  if (index >= count) throw const FormatException('Wrong place in batch');
  final claims = input.claims();
  final proofLength = input.u8();
  if (proofLength != merkleProofLength(index, count)) {
    throw const FormatException('Wrong proof length');
  }
  return BatchItemEnvelope(
    algorithm: algorithm,
    keyId: keyId,
    batchId: batchId,
    salt: salt,
    index: index,
    count: count,
    claims: claims,
    proof: [for (var i = 0; i < proofLength; i++) input.bytes(32)],
  );
}

BatchSignatureEnvelope _batchSignature(_Reader input) {
  final algorithm = input.algorithm();
  final keyId = input.bytes(16);
  final batchId = input.bytes(16);
  final count = input.u32();
  if (count == 0) throw const FormatException('Empty batch');
  return BatchSignatureEnvelope(
    algorithm: algorithm,
    keyId: keyId,
    batchId: batchId,
    count: count,
    root: input.bytes(32),
    name: input.text8(),
    issuedAt: input.time(),
    signature: input.bytes(algorithm.signatureBytes),
  );
}

IdentityEnvelope _identity(_Reader input) {
  final algorithm = input.algorithm();
  return IdentityEnvelope(
    algorithm: algorithm,
    publicKey: input.bytes(algorithm.publicKeyBytes),
    name: input.text8(),
    signature: input.bytes(algorithm.signatureBytes),
  );
}

/// The text for a black-and-white QR code.
String envelopeToText(Uint8List envelope) =>
    '$envelopeTextPrefix${base45Encode(envelope)}';

/// The envelope bytes in a scanned text. Null if it is some other QR code.
/// Throws [FormatException] if it is one of ours but damaged.
Uint8List? envelopeFromText(String text) {
  if (!text.startsWith(envelopeTextPrefix)) return null;
  if (text.length > _maxEnvelopeBytes * 3 ~/ 2 + envelopeTextPrefix.length) {
    throw const FormatException('Too long');
  }
  return base45Decode(text.substring(envelopeTextPrefix.length));
}

class _Writer {
  final _out = BytesBuilder();

  Uint8List take() => _out.takeBytes();

  void u8(int value) => _out.addByte(value);

  void u32(int value) {
    if (value < 0 || value > _maxU32) throw ArgumentError('Number too large');
    _out.add([value >> 24, value >> 16 & 255, value >> 8 & 255, value & 255]);
  }

  void bytes(List<int> value, [int? length]) {
    if (length != null && value.length != length) {
      throw ArgumentError('Wrong field length');
    }
    _out.add(value);
  }

  void text8(String value) {
    final text = utf8.encode(value);
    if (text.length > 0xff) throw ArgumentError('Text too long');
    u8(text.length);
    bytes(text);
  }

  void text16(String value) {
    final text = utf8.encode(value);
    if (text.length > 0xffff) throw ArgumentError('Text too long');
    u8(text.length >> 8);
    u8(text.length & 255);
    bytes(text);
  }

  void time(DateTime value) =>
      u32((value.millisecondsSinceEpoch / 1000).floor());

  void claims(Claims claims) {
    text8(claims.title);
    text16(claims.content);
    time(claims.issuedAt);
    final expiresAt = claims.expiresAt;
    if (expiresAt == null) {
      u32(0);
    } else {
      // 0 would mean "never".
      if (expiresAt.millisecondsSinceEpoch < 1000) {
        throw ArgumentError('Expires too early');
      }
      time(expiresAt);
    }
  }
}

class _Reader {
  _Reader(this._data);
  final Uint8List _data;
  int _at = 0;

  Uint8List bytes(int length) {
    if (length > _data.length - _at) throw const FormatException('Too short');
    // A copy, so that nobody can change it from outside.
    final part = _data.sublist(_at, _at + length);
    _at += length;
    return part;
  }

  void end() {
    if (_at != _data.length) throw const FormatException('Too long');
  }

  int u8() => bytes(1)[0];

  int u32() {
    final b = bytes(4);
    return b[0] << 24 | b[1] << 16 | b[2] << 8 | b[3];
  }

  String text8() => _text(u8());

  String text16() => _text(u8() << 8 | u8());

  String _text(int length) {
    final part = bytes(length);
    final text = utf8.decode(part);
    // Dart drops a byte order mark. Keep it, or the signature would not match.
    final hasMark =
        length >= 3 && part[0] == 0xef && part[1] == 0xbb && part[2] == 0xbf;
    return hasMark ? '\ufeff$text' : text;
  }

  DateTime time() => _toTime(u32());

  SignatureAlgorithm algorithm() {
    final id = u8();
    for (final algorithm in SignatureAlgorithm.values) {
      if (algorithm.id == id) return algorithm;
    }
    throw const FormatException('Unknown algorithm');
  }

  Claims claims() {
    final title = text8();
    final content = text16();
    final issuedAt = time();
    final expiresAt = u32();
    return Claims(
      title: title,
      content: content,
      issuedAt: issuedAt,
      expiresAt: expiresAt == 0 ? null : _toTime(expiresAt),
    );
  }
}

DateTime _toTime(int seconds) =>
    DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
