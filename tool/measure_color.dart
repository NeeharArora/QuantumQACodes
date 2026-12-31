// Measures how often a simulated camera reads a color code in one frame:
//
//   flutter test tool/measure_color.dart
//
// It takes a few minutes. A simulation is not a printed code, so use it to
// compare two versions of the reader, not to promise anything.
import 'dart:isolate';
import 'dart:math';

import 'package:color_qr/src/color/code_image.dart';
import 'package:color_qr/src/color/color_layer.dart';
import 'package:color_qr/src/color/color_split.dart';
import 'package:color_qr/src/color/frame_scanner.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import '../test/camera_simulator.dart';

const _framesEach = 20;

/// [size] is pixels per module.
Shot _shot(
  int seed, {
  double size = 6,
  double? tilt,
  double blur = 1,
  double noise = 0.02,
  List<double> light = const [0.9, 0.8, 0.65],
  double uneven = 0.3,
  double crossTalk = 0.15,
  bool isPrinted = false,
  double bend = 0,
}) {
  final random = Random(seed);
  return Shot(
    seed: seed,
    pixelsPerModule: size,
    rotation: random.nextDouble() * 360,
    tilt: tilt ?? random.nextDouble() * 20,
    blur: blur,
    noise: noise,
    light: light,
    uneven: uneven,
    crossTalk: crossTalk,
    isPrinted: isPrinted,
    bend: bend,
  );
}

final _cases = <String, Shot Function(int seed)>{
  'screen': _shot,
  for (final size in [5.0, 4.0, 3.5, 3.0, 2.5, 2.2, 2.0])
    'screen, $size px per module': (seed) => _shot(seed, size: size, blur: 0.8),
  for (final blur in [2.0, 2.5, 3.0, 3.5])
    'screen, blur $blur': (seed) => _shot(seed, blur: blur),
  for (final leak in [0.25, 0.4, 0.5])
    'screen, leaking $leak': (seed) => _shot(seed, crossTalk: leak),
  'screen, warm lamp': (seed) => _shot(seed, light: [0.8, 0.5, 0.2]),
  'screen, dim': (seed) => _shot(seed, light: [0.2, 0.16, 0.12], noise: 0.03),
  'screen, very dark': (seed) =>
      _shot(seed, light: [0.08, 0.06, 0.04], noise: 0.05),
  'screen, uneven 0.7': (seed) => _shot(seed, uneven: 0.7),
  for (final tilt in [35.0, 45.0, 55.0])
    'screen, tilt $tilt': (seed) => _shot(seed, tilt: tilt),
  'paper': (seed) => _shot(seed, isPrinted: true),
  for (final size in [5.0, 4.5, 4.0, 3.5, 3.0])
    'paper, $size px per module': (seed) =>
        _shot(seed, size: size, blur: 0.8, isPrinted: true),
  for (final blur in [1.5, 2.0, 2.5])
    'paper, blur $blur': (seed) => _shot(seed, blur: blur, isPrinted: true),
  'paper, warm lamp': (seed) =>
      _shot(seed, light: [0.8, 0.5, 0.2], isPrinted: true),
  'paper, dim': (seed) =>
      _shot(seed, light: [0.2, 0.16, 0.12], noise: 0.03, isPrinted: true),
  for (final bend in [1.0, 2.0, 4.0])
    'paper, bent by $bend modules': (seed) =>
        _shot(seed, bend: bend, isPrinted: true),
  for (final quality in [70, 80, 90])
    for (final size in [6.0, 5.0, 4.0]) ...{
      'screen, JPEG $quality, $size px per module': (seed) =>
          _shot(seed, size: size),
      'paper, JPEG $quality, $size px per module': (seed) =>
          _shot(seed, size: size, isPrinted: true),
    },
};

Frame _maybeJpeg(Frame frame, String name) {
  final quality = RegExp(r'JPEG (\d+)').firstMatch(name)?.group(1);
  if (quality == null) return frame;
  final photo = img
      .decodeJpg(frame.jpeg(quality: int.parse(quality)))!
      .convert(numChannels: 4);
  final bytes = photo.getBytes(order: img.ChannelOrder.bgra);
  return Frame(bytes, photo.width, photo.height, photo.width * 4);
}

typedef _Row = ({int codes, int layers, int milliseconds});

Future<_Row> _measure(String name, CodeGrid grid, Uint8List envelope) async {
  final shot = _cases[name]!;
  var codes = 0, layers = 0;
  final watch = Stopwatch();
  for (var seed = 1; seed <= _framesEach; seed++) {
    final frame = _maybeJpeg(takePhoto(grid, shot(seed)), name);
    final found = LayerSet();
    watch.start();
    final result = await scanPixels(
      Pixels(
        frame.bgra,
        width: frame.width,
        height: frame.height,
        rowStride: frame.rowStride,
        bgra: true,
      ),
      found,
      tryInvert: false,
    );
    watch.stop();
    layers += found.found;
    if (listEquals(result?.envelope, envelope)) codes++;
  }
  return (
    codes: codes,
    layers: layers,
    milliseconds: watch.elapsedMilliseconds ~/ _framesEach,
  );
}

/// To try only some cases:
/// `flutter test tool/measure_color.dart --dart-define=only=paper`
const _only = String.fromEnvironment('only');

void main() {
  test('measure', () async {
    const url = 'https://example.com/a/longer/link?with=some&more=text';
    final sizes = [6.0, 3.0, 2.0];
    for (final size in _only.isEmpty ? sizes : <double>[]) {
      var read = 0, wrong = 0;
      for (var seed = 1; seed <= _framesEach; seed++) {
        final frame = takePhoto(
          textGrid(url),
          _shot(seed, size: size, isPrinted: true),
        );
        final found = LayerSet();
        final result = await scanPixels(
          Pixels(
            frame.bgra,
            width: frame.width,
            height: frame.height,
            rowStride: frame.rowStride,
            bgra: true,
          ),
          found,
          tryInvert: false,
        );
        if (result?.text == url) read++;
        if (found.found > 0) wrong++;
      }
      debugPrint(
        'ordinary, $size px per module: $read/$_framesEach, '
        'taken for color: $wrong',
      );
    }
    for (final length in [2800, 3700]) {
      final random = Random(length);
      final envelope = Uint8List.fromList([
        for (var i = 0; i < length; i++) random.nextInt(256),
      ]);
      final grid = colorGrid(envelope);
      debugPrint('$length bytes, ${grid.size} modules');
      final names = [
        for (final name in _cases.keys)
          if (name.contains(RegExp(_only))) name,
      ];
      var next = 0;
      Future<void> work() async {
        while (next < names.length) {
          final name = names[next++];
          final row = await Isolate.run(() => _measure(name, grid, envelope));
          debugPrint(
            '${name.padRight(30)} ${row.codes}/$_framesEach codes  '
            '${row.layers}/${_framesEach * 3} layers  ${row.milliseconds} ms',
          );
        }
      }

      await Future.wait([for (var i = 0; i < 4; i++) work()]);
    }
  }, timeout: const Timeout(Duration(minutes: 30)));
}
