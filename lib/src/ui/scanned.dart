import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../color/code_reader.dart';
import '../core/envelope.dart';
import '../core/envelope_codec.dart';

/// What the camera or a photo gave us, taken apart but not yet checked.
class Scanned {
  const Scanned({required this.id, this.envelope, this.text});

  factory Scanned.read(ReadResult result) {
    final text = result.text;
    final id = sha256
        .convert(result.envelope ?? utf8.encode(text ?? ''))
        .toString();
    try {
      final bytes =
          result.envelope ?? (text == null ? null : envelopeFromText(text));
      if (bytes == null) return Scanned(id: id, text: text);
      final envelope = decodeEnvelope(bytes);
      if (envelope is PlainEnvelope) {
        return Scanned(id: id, text: envelope.content);
      }
      return Scanned(id: id, envelope: envelope);
    } on FormatException {
      return Scanned(id: id);
    }
  }

  /// Tells one code from another.
  final String id;

  /// One of our signed kinds.
  final Envelope? envelope;

  /// The text of a code without a signature. If this and [envelope] are null,
  /// the code looks like ours but can't be read.
  final String? text;
}
