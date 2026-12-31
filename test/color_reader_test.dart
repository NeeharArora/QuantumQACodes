import 'dart:math';
import 'dart:typed_data';

import 'package:color_qr/src/color/code_image.dart';
import 'package:color_qr/src/color/code_reader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'camera_simulator.dart';

/// About the size of a code signed with ML-DSA-44.
final _envelope = _random(2800, 1);
final _grid = colorGrid(_envelope);

Uint8List _random(int length, int seed) {
  final random = Random(seed);
  return Uint8List.fromList([
    for (var i = 0; i < length; i++) random.nextInt(256),
  ]);
}

extension on CodeReader {
  Future<ReadResult?> readFrame(Frame frame) => readPixels(
    frame.bgra,
    width: frame.width,
    height: frame.height,
    rowStride: frame.rowStride,
    bgra: true,
  );
}

/// [grid] with stains over all layers but one, too large to correct.
CodeGrid _onlyLayer(CodeGrid grid, int layer) {
  final kept = 0xFF000000 | 0xFF0000 >> 8 * layer;
  final from = grid.size * grid.size ~/ 3, to = 2 * from;
  return CodeGrid(
    size: grid.size,
    version: grid.version,
    argb: Uint32List.fromList([
      for (var i = 0; i < grid.argb.length; i++)
        i > from && i < to ? grid.argb[i] & kept : grid.argb[i],
    ]),
  );
}

void main() {
  // Each of these is read from a single frame. tool/measure_color.dart measures
  // how often that works.
  const shots = {
    'a good shot': Shot(),
    'turned and tilted': Shot(rotation: 130, tilt: 35),
    'warm, dim and uneven light': Shot(
      rotation: 20,
      tilt: 10,
      blur: 1,
      noise: 0.02,
      light: [0.35, 0.22, 0.1],
      uneven: 0.4,
    ),
    'leaking channels': Shot(rotation: 7, blur: 1, crossTalk: 0.25),
    'ink on paper': Shot(
      rotation: -12,
      tilt: 15,
      blur: 1,
      noise: 0.02,
      light: [0.8, 0.6, 0.35],
      uneven: 0.3,
      crossTalk: 0.15,
      isPrinted: true,
    ),
    'blurred': Shot(rotation: 5, blur: 2.5, noise: 0.02, crossTalk: 0.15),
    'far away': Shot(rotation: 3, pixelsPerModule: 3, crossTalk: 0.15),
  };
  for (final MapEntry(key: name, value: shot) in shots.entries) {
    test('reads a color code: $name', () async {
      final reader = CodeReader();
      final result = await reader.readFrame(takePhoto(_grid, shot));
      expect(result?.envelope, _envelope);
      expect(result!.isColor, isTrue);
      expect(reader.progress, 1);
    });
  }

  test('reads a color code from a JPEG photo at quality 70', () async {
    const shot = Shot(rotation: 8, tilt: 10, blur: 1, crossTalk: 0.15);
    final photo = takePhoto(_grid, shot).jpeg();
    expect((await CodeReader().readImage(photo))?.envelope, _envelope);
  });

  test('reads a sideways photo with an EXIF rotation', () async {
    final photo = img.decodeJpg(takePhoto(_grid, const Shot()).jpeg())!;
    photo.exif.imageIfd.orientation = 6;
    final result = await CodeReader().readImage(img.encodeJpg(photo));
    expect(result?.envelope, _envelope);
  });

  test('reads a photo of 24 megapixels', () async {
    final frame = takePhoto(_grid, const Shot());
    final large = img.copyResize(
      img.decodeJpg(frame.jpeg())!,
      width: 4240,
      height: 5660,
    );
    final result = await CodeReader().readImage(img.encodeJpg(large));
    expect(result?.envelope, _envelope);
  });

  test('reads ordinary codes in frames without color', () async {
    const shot = Shot(
      rotation: 20,
      tilt: 20,
      blur: 1,
      noise: 0.03,
      light: [0.5, 0.35, 0.2],
      uneven: 0.4,
      pixelsPerModule: 9,
    );
    final reader = CodeReader();
    final text = await reader.readFrame(
      takePhoto(textGrid('https://example.com'), shot),
    );
    expect(text?.text, 'https://example.com');
    final black = await reader.readFrame(
      takePhoto(blackGrid(_random(200, 2)), shot),
    );
    expect(black?.envelope, _random(200, 2));
    expect(black!.isColor, isFalse);
    expect(reader.progress, 0);
  });

  test('reads light codes on dark within three frames', () async {
    final frame = takePhoto(
      textGrid('dark mode'),
      const Shot(pixelsPerModule: 9),
    );
    // A negative.
    for (var i = 0; i < frame.bgra.length; i++) {
      if (i % 4 != 3) frame.bgra[i] ^= 0xFF;
    }
    final reader = CodeReader();
    final results = [for (var i = 0; i < 3; i++) await reader.readFrame(frame)];
    expect(results.nonNulls.firstOrNull?.text, 'dark mode');
  });

  test('collects layers from several frames', () async {
    final reader = CodeReader();
    for (var layer = 0; layer < 3; layer++) {
      expect(reader.progress, closeTo(layer / 3, 0.01));
      final frame = takePhoto(_onlyLayer(_grid, layer), const Shot());
      final result = await reader.readFrame(frame);
      expect(result?.envelope, layer < 2 ? isNull : _envelope);
    }
    expect(reader.progress, 1);
  });

  test('another code starts over, and reset forgets', () async {
    final reader = CodeReader();
    final other = colorGrid(_random(2800, 9));
    await reader.readFrame(takePhoto(_onlyLayer(_grid, 0), const Shot()));
    await reader.readFrame(takePhoto(_onlyLayer(_grid, 1), const Shot()));
    expect(reader.progress, closeTo(2 / 3, 0.01));
    await reader.readFrame(takePhoto(_onlyLayer(other, 2), const Shot()));
    expect(reader.progress, closeTo(1 / 3, 0.01));
    reader.reset();
    expect(reader.progress, 0);
    final result = await reader.readFrame(takePhoto(_grid, const Shot()));
    expect(result?.envelope, _envelope);
  });

  test('never joins the layers of two codes', () async {
    final other = colorGrid(_random(2800, 9));
    final mixed = CodeGrid(
      size: _grid.size,
      version: _grid.version,
      argb: Uint32List.fromList([
        for (var i = 0; i < _grid.argb.length; i++)
          (_grid.argb[i] & 0xFFFFFF00) | (other.argb[i] & 0xFF),
      ]),
    );
    final reader = CodeReader();
    for (var i = 0; i < 3; i++) {
      expect(await reader.readFrame(takePhoto(mixed, const Shot())), isNull);
      expect(reader.progress, lessThan(1));
    }
  });

  test('survives noise, wrong sizes and broken files', () async {
    final reader = CodeReader();
    final noise = _random(640 * 480 * 4, 3);
    Future<ReadResult?> read(int width, int height, int rowStride) =>
        reader.readPixels(
          noise,
          width: width,
          height: height,
          rowStride: rowStride,
          bgra: true,
        );
    expect(await read(640, 480, 2560), isNull);
    expect(await read(640, 481, 2560), isNull);
    expect(await read(641, 480, 2560), isNull);
    expect(await read(0, 0, 0), isNull);
    expect(await read(-5, 100, 2560), isNull);
    final png = gridToPng(_grid, pixels: 400);
    for (final file in [
      Uint8List(0),
      _random(1000, 4),
      png.sublist(0, 100),
      png.sublist(0, png.length ~/ 2),
    ]) {
      expect(await reader.readImage(file), isNull);
    }
    expect(reader.progress, 0);
  });

  test('skips frames while busy', () async {
    final reader = CodeReader();
    final frame = takePhoto(_grid, const Shot());
    final first = reader.readFrame(frame);
    expect(await reader.readFrame(frame), isNull);
    expect((await first)?.envelope, _envelope);
  });

  test('reads a code on a transparent background', () async {
    final grid = textGrid('clear');
    final image = img.Image(width: 330, height: 330, numChannels: 4);
    for (final pixel in image) {
      final x = pixel.x ~/ 10 - 4, y = pixel.y ~/ 10 - 4;
      final inside = x >= 0 && y >= 0 && x < grid.size && y < grid.size;
      if (inside && grid.argb[y * grid.size + x] == 0xFF000000) pixel.a = 255;
    }
    final result = await CodeReader().readImage(img.encodePng(image));
    expect(result?.text, 'clear');
  });
}
