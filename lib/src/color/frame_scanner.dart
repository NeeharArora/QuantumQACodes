import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_zxing/scanner.dart';

import '../core/envelope_codec.dart';
import 'code_reader.dart';
import 'color_layer.dart';
import 'color_split.dart';

/// A module needs about 2.5 pixels. Below this it is not worth trying.
const _minPixelsPerModule = 1.7;

/// Share of clearly colored modules from which a code counts as a color code.
/// Printed ones have 0.3 and more, black and white ones about 0.
const _minColorShare = 0.15;

/// Looks for an ordinary QR code in [pixels], then for the layers of a color
/// code that are still missing in [found]. Runs in the background isolate.
Future<ReadResult?> scanPixels(
  Pixels pixels,
  LayerSet found, {
  required bool tryInvert,
}) async {
  final codes =
      await BarcodeReader(
        // Without Micro QR, which is easily seen in the corners of a color code.
        formats: const {BarcodeFormat.qrCodeModel2},
        options: ReaderOptions(tryInvert: tryInvert, returnErrors: true),
      ).readAllPixels(
        PixelBuffer(
          pixels.bytes,
          width: pixels.width,
          height: pixels.height,
          rowStride: pixels.rowStride,
          layout: pixels.bgra ? PixelLayout.bgra : PixelLayout.rgba,
        ),
      );
  for (final code in codes) {
    if (code.isValid && !isLayer(code.bytes)) return _ordinary(code);
  }

  // To zxing a color code looks like a QR code with a wrong checksum, or like
  // its green layer. Either way it knows where the code is. Its first find is
  // from the sharpest version of the picture.
  final places = [
    for (final code in codes)
      if (_placeOf(code) case final place?) (code: code, place: place),
  ];
  for (final (:code, :place) in places.take(3)) {
    final split = ColorSplit(pixels, place);
    if (split.colorShare < _minColorShare) continue;
    if (code.isValid) found.add(code.bytes);
    final any = await _readLayers(split, found);
    if (found.found == 3) {
      final envelope = found.join();
      if (envelope == null) return null;
      return ReadResult(envelope: envelope, isColor: true);
    }
    if (any || code.isValid) return null;
  }
  return null;
}

ReadResult _ordinary(Barcode code) {
  try {
    final envelope = envelopeFromText(code.text);
    if (envelope != null) return ReadResult(envelope: envelope);
  } on FormatException {
    // It only looks like one of ours, so show what it says.
  }
  return ReadResult(text: code.text);
}

CodePlace? _placeOf(Barcode code) {
  final modules = code.symbol?.width ?? 0;
  if (modules < 21 || modules > 177) return null;
  final place = CodePlace([
    for (final corner in code.position.corners) ...[corner.dx, corner.dy],
  ], modules);
  return place.pixelsPerModule >= _minPixelsPerModule ? place : null;
}

/// Adds the missing layers to [found]. Returns whether it found any.
Future<bool> _readLayers(ColorSplit split, LayerSet found) async {
  if (found.found == 3) return false;
  var any = false;
  for (final recipe in split.recipes) {
    final left = [0, 1, 2];
    // A layer of another code makes the earlier ones missing, so look again
    // after each one.
    while (true) {
      final channel = left.where((layer) => !found.has(layer)).firstOrNull;
      if (channel == null) break;
      left.remove(channel);
      final layer = await _readLayer(split, channel, recipe);
      if (layer == null) continue;
      any = true;
      found.add(layer);
    }
    if (found.found == 3) break;
  }
  return any;
}

/// Lets zxing correct the errors in a layer and decode it.
Future<Uint8List?> _readLayer(
  ColorSplit split,
  int channel,
  Recipe recipe,
) async {
  final (:pixels, :side) = _drawLayer(
    split.layer(channel, recipe),
    split.modules,
  );
  final code = await const BarcodeReader(
    formats: {BarcodeFormat.qrCodeModel2},
    options: ReaderOptions(
      isPure: true,
      tryInvert: false,
      tryRotate: false,
      tryDownscale: false,
      binarizer: Binarizer.boolCast,
    ),
  ).readPixels(PixelBuffer(pixels, width: side, height: side));
  return code != null && isLayer(code.bytes) ? code.bytes : null;
}

/// Draws a layer with 3 pixels per module. The finder patterns are always the
/// same, so they are drawn perfectly.
({Uint8List pixels, int side}) _drawLayer(Uint8List light, int modules) {
  const scale = 3;
  final side = (modules + 2) * scale;
  final pixels = Uint8List(side * side)..fillRange(0, side * side, 255);
  for (var y = 0; y < modules; y++) {
    for (var x = 0; x < modules; x++) {
      if (_finder(x, y, modules) ?? light[y * modules + x] == 1) continue;
      for (var i = 0; i < scale; i++) {
        final from = ((y + 1) * scale + i) * side + (x + 1) * scale;
        pixels.fillRange(from, from + scale, 0);
      }
    }
  }
  return (pixels: pixels, side: side);
}

/// Whether a module of a finder pattern is light. Null for other modules.
bool? _finder(int x, int y, int modules) {
  final right = x >= modules - 8, bottom = y >= modules - 8;
  if ((x > 7 && !right) || (y > 7 && !bottom) || (right && bottom)) return null;
  final column = right ? modules - 1 - x : x;
  final row = bottom ? modules - 1 - y : y;
  final ring = max((column - 3).abs(), (row - 3).abs());
  return ring == 2 || ring == 4;
}
