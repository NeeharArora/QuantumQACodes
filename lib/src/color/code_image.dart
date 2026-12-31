import 'dart:convert';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:qr/qr.dart';

import '../core/envelope_codec.dart';
import 'color_layer.dart';

/// A code as a square of modules, without its quiet zone.
class CodeGrid {
  const CodeGrid({
    required this.size,
    required this.argb,
    required this.version,
  });

  /// Modules on each side.
  final int size;

  /// One opaque color per module, row by row.
  final Uint32List argb;

  /// The QR version, 1 to 40.
  final int version;
}

/// The content doesn't fit in the largest code.
class TooLongException implements Exception {
  const TooLongException(this.limit);

  /// The most that fits: bytes of text for [textGrid], bytes of the envelope
  /// for [blackGrid] and [colorGrid].
  final int limit;

  @override
  String toString() => 'Too long: at most $limit bytes fit in this code';
}

/// Above this version a code is hard to scan from a phone screen, so error
/// correction gives way to larger modules.
const _comfortableVersion = 25;

/// An ordinary QR code that any phone reads.
CodeGrid textGrid(String text) {
  // Digits and capitals take less room. Other text is plain UTF-8 without a
  // character set mark, because some readers don't know that mark.
  final isShort = RegExp(r'^[0-9A-Z $%*+./:-]+$').hasMatch(text);
  return _blackAndWhite(
    isShort
        ? QrPayload.fromString(text)
        : QrPayload.fromTypedData(utf8.encode(text)),
    2953,
  );
}

/// A black-and-white code with a signed envelope.
CodeGrid blackGrid(Uint8List envelope) =>
    _blackAndWhite(QrPayload.fromString(envelopeToText(envelope)), 2860);

/// A color code: three QR codes of the same size in red, green and blue.
CodeGrid colorGrid(Uint8List envelope) {
  const limit = 3 * (2953 - layerHeaderBytes);
  if (envelope.length > limit) throw const TooLongException(limit);
  final layers = [
    for (final layer in splitLayers(envelope)) QrPayload.fromTypedData(layer),
  ];
  // The first layer is the longest, so it decides the size of all.
  final first = _bestCode(layers.first)!;
  // One mask for all layers keeps the fixed patterns black and white. That is
  // how a reader finds the code before it knows anything about its colors.
  final mask = QrImage(first).maskPattern;
  final images = [
    for (final payload in layers)
      QrImage.withMaskPattern(
        QrCode(
          payload: payload,
          errorCorrectLevel: first.errorCorrectLevel,
          minTypeNumber: first.typeNumber,
        ),
        mask,
      ),
  ];
  return _grid(first, (row, column) {
    var color = 0xFF000000;
    for (var layer = 0; layer < 3; layer++) {
      if (!images[layer].isDark(row, column)) color |= 0xFF0000 >> 8 * layer;
    }
    return color;
  });
}

/// The grid as a PNG with a quiet zone of 4 modules. The image is at most
/// [pixels] wide, because every module gets the same whole number of pixels.
Uint8List gridToPng(CodeGrid grid, {int pixels = 1600}) {
  final modules = grid.size + 8;
  final scale = pixels < modules ? 1 : pixels ~/ modules;
  final width = modules * scale;
  final bytes = Uint8List(width * width * 3)
    ..fillRange(0, width * width * 3, 255);
  for (var row = 0; row < grid.size; row++) {
    final start = (row + 4) * scale * width * 3;
    var at = start + 4 * scale * 3;
    for (var column = 0; column < grid.size; column++) {
      final color = grid.argb[row * grid.size + column];
      for (var i = 0; i < scale; i++) {
        bytes[at++] = color >> 16;
        bytes[at++] = color >> 8;
        bytes[at++] = color;
      }
    }
    for (var i = 1; i < scale; i++) {
      bytes.setRange(
        start + i * width * 3,
        start + (i + 1) * width * 3,
        bytes,
        start,
      );
    }
  }
  return img.encodePng(
    img.Image.fromBytes(
      width: width,
      height: width,
      bytes: bytes.buffer,
      numChannels: 3,
    ),
  );
}

CodeGrid _blackAndWhite(QrPayload payload, int limit) {
  final code = _bestCode(payload);
  if (code == null) throw TooLongException(limit);
  final image = QrImage(code);
  return _grid(
    code,
    (row, column) => image.isDark(row, column) ? 0xFF000000 : 0xFFFFFFFF,
  );
}

CodeGrid _grid(QrCode code, int Function(int row, int column) color) {
  final size = code.moduleCount;
  final argb = Uint32List(size * size);
  for (var i = 0; i < argb.length; i++) {
    argb[i] = color(i ~/ size, i % size);
  }
  return CodeGrid(size: size, argb: argb, version: code.typeNumber);
}

/// Level M while the code stays comfortable, else L. Then the best level that
/// fits in the same version, because that costs nothing.
QrCode? _bestCode(QrPayload payload) {
  QrCode? code(QrErrorCorrectLevel level) {
    try {
      return QrCode(payload: payload, errorCorrectLevel: level);
    } on InputTooLongException {
      return null;
    }
  }

  var best = code(QrErrorCorrectLevel.low);
  final medium = code(QrErrorCorrectLevel.medium);
  if (best == null || medium == null) return best;
  if (medium.typeNumber <= _comfortableVersion) best = medium;
  for (final level in [
    QrErrorCorrectLevel.medium,
    QrErrorCorrectLevel.quartile,
    QrErrorCorrectLevel.high,
  ]) {
    final better = code(level);
    if (better == null || better.typeNumber > best!.typeNumber) break;
    best = better;
  }
  return best;
}
