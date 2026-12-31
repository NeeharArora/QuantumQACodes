import 'dart:typed_data';

import '../color/code_image.dart';
import '../core/envelope.dart';
import '../core/envelope_codec.dart';
import '../core/signer.dart';

/// The heavy work of making codes. Each function gives a job for `Work`, and
/// stands alone here so that the job takes nothing else along.

/// One code: ordinary [text], or an [envelope] in color or black and white.
class CodeSource {
  const CodeSource.text(String this.text) : envelope = null, isColor = false;
  const CodeSource.envelope(Uint8List this.envelope, {required this.isColor})
    : text = null;

  final String? text;
  final Uint8List? envelope;
  final bool isColor;

  /// Throws [TooLongException].
  CodeGrid toGrid() => switch (envelope) {
    null => textGrid(text!),
    final envelope when isColor => colorGrid(envelope),
    final envelope => blackGrid(envelope),
  };
}

CodeGrid Function() gridJob(CodeSource source) => source.toGrid;

Uint8List Function() pictureJob(CodeSource source, int pixels) =>
    () => gridToPng(source.toGrid(), pixels: pixels);

/// Gives the envelope, if it fits in a code.
Uint8List Function() signJob(
  Signer signer,
  Claims claims, {
  required bool isColor,
}) => () {
  final envelope = encodeEnvelope(signer.sign(claims));
  CodeSource.envelope(envelope, isColor: isColor).toGrid();
  return envelope;
};

Uint8List Function() identityJob(Signer signer, String name) =>
    () => encodeEnvelope(signer.identity(name));

/// The signature first, then the items.
List<Uint8List> Function() batchJob(
  Signer signer,
  String name,
  List<Claims> claims,
) => () {
  final batch = signer.signBatch(name, claims);
  final items = [for (final item in batch.items) encodeEnvelope(item)];
  // If the longest fits, all do.
  blackGrid(items.reduce((a, b) => a.length >= b.length ? a : b));
  return [encodeEnvelope(batch.signature), ...items];
};
