import 'dart:math';
import 'dart:typed_data';

import 'package:color_qr/src/color/code_image.dart';
import 'package:color_qr/src/color/code_reader.dart';
import 'package:color_qr/src/core/envelope_codec.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

Uint8List _random(int length) {
  final random = Random(length);
  return Uint8List.fromList([
    for (var i = 0; i < length; i++) random.nextInt(256),
  ]);
}

void main() {
  test('texts come back', () async {
    for (final text in [
      'A',
      '12345',
      'HTTPS://EXAMPLE.COM/A',
      'https://example.com/a?b=c',
      'Grüße aus Köln',
      'नमस्ते 🙏 こんにちは',
      'x' * 2953,
    ]) {
      final result = await CodeReader().readImage(gridToPng(textGrid(text)));
      expect(result?.text, text);
      expect(result!.envelope, isNull);
      expect(result.isColor, isFalse);
    }
  });

  test('envelopes come back, black and in color', () async {
    for (final length in [1, 5, 300, 2800, 2860, 3700, 8835]) {
      final envelope = _random(length);
      final reader = CodeReader();
      final color = await reader.readImage(gridToPng(colorGrid(envelope)));
      expect(color?.envelope, envelope, reason: '$length bytes in color');
      expect(color!.isColor, isTrue);
      expect(reader.progress, 1);
      if (length > 2860) continue;
      final black = await reader.readImage(gridToPng(blackGrid(envelope)));
      expect(black?.envelope, envelope, reason: '$length bytes in black');
      expect(black!.isColor, isFalse);
    }
  });

  test('sizes stay as planned', () {
    expect(colorGrid(_random(2800)).size, 117);
    expect(colorGrid(_random(3700)).size, 117);
    expect(blackGrid(_random(2800)).size, 177);
    expect(textGrid('https://example.com').size, lessThanOrEqualTo(25));
  });

  test('says how much fits', () {
    Matcher tooLong(int limit) =>
        throwsA(isA<TooLongException>().having((e) => e.limit, 'limit', limit));
    expect(() => colorGrid(_random(8836)), tooLong(8835));
    expect(() => blackGrid(_random(2861)), tooLong(2860));
    expect(() => textGrid('x' * 2954), tooLong(2953));
  });

  test('a text that only looks like ours stays a text', () async {
    const text = '${envelopeTextPrefix}ABC~';
    final result = await CodeReader().readImage(gridToPng(textGrid(text)));
    expect(result?.text, text);
  });

  test('the image has whole modules and a quiet zone', () {
    final grid = textGrid('A');
    final png = img.decodePng(gridToPng(grid, pixels: 300))!;
    final scale = 300 ~/ 29;
    expect(png.width, 29 * scale);
    expect(png.height, png.width);
    for (var i = 0; i < png.width; i++) {
      expect(png.getPixel(i, 4 * scale - 1).r, 255);
      expect(png.getPixel(4 * scale - 1, i).r, 255);
    }
    expect(png.getPixel(4 * scale, 4 * scale).r, 0);
  });
}
