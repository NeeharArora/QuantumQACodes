import 'dart:math';
import 'dart:typed_data';

import 'package:color_qr/src/color/code_image.dart';
import 'package:image/image.dart' as img;

/// How a simulated camera sees a code. The defaults are a good shot.
class Shot {
  const Shot({
    this.width = 1080,
    this.height = 1920,
    this.pixelsPerModule = 6,
    this.rotation = 0,
    this.tilt = 0,
    this.blur = 0.7,
    this.noise = 0.01,
    this.light = const [1, 1, 1],
    this.uneven = 0,
    this.crossTalk = 0,
    this.isPrinted = false,
    this.halfColor = true,
    this.bend = 0,
    this.seed = 1,
  });

  final int width;
  final int height;

  /// Camera pixels per module in the middle of the code, before tilt.
  final double pixelsPerModule;

  /// Degrees in the image plane.
  final double rotation;

  /// Degrees the code leans away from the camera.
  final double tilt;

  /// Sigma of the blur in pixels.
  final double blur;

  /// Sensor noise at full brightness, as a share of it.
  final double noise;

  /// Brightness of red, green and blue: exposure and white balance.
  final List<double> light;

  /// How much darker one corner of the picture is, 0 to 1.
  final double uneven;

  /// Share of a channel that leaks to the other two.
  final double crossTalk;

  /// Cyan, magenta and yellow ink on paper instead of a screen.
  final bool isPrinted;

  /// Whether color has half the resolution, as cameras deliver it.
  final bool halfColor;

  /// How far the middle of the paper is bent sideways, in modules.
  final double bend;
  final int seed;
}

class Frame {
  const Frame(this.bgra, this.width, this.height, this.rowStride);
  final Uint8List bgra;
  final int width;
  final int height;
  final int rowStride;

  Uint8List jpeg({int quality = 70}) => img.encodeJpg(
    img.Image.fromBytes(
      width: width,
      height: height,
      bytes: bgra.buffer,
      rowStride: rowStride,
      numChannels: 4,
      order: img.ChannelOrder.bgra,
    ),
    quality: quality,
    chroma: img.JpegChroma.yuv420,
  );
}

double _toSrgb(double v) =>
    v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055;

final _srgbTable = Uint8List.fromList([
  for (var i = 0; i <= 4096; i++) (_toSrgb(i / 4096) * 255).round(),
]);

/// What each ink leaves of red, green and blue light: cyan, magenta, yellow.
const _inks = [
  [0.04, 0.34, 0.72],
  [0.78, 0.04, 0.22],
  [0.97, 0.80, 0.05],
];

/// A photo of [grid] on a gray table.
Frame takePhoto(CodeGrid grid, Shot shot) {
  final random = Random(shot.seed);
  final width = shot.width, height = shot.height;
  final colors = _seenColors(grid, shot);
  final light = Float32List(width * height * 3);
  final modules = grid.size + 8;

  // Camera at distance [far] modules, looking at the middle of the code.
  final far = modules * 1.6;
  final focal = shot.pixelsPerModule * far;
  final angle = shot.rotation * pi / 180, lean = shot.tilt * pi / 180;
  final cosA = cos(angle), sinA = sin(angle);
  final cosT = cos(lean), sinT = sin(lean);
  final middleX = width / 2 + random.nextDouble(), middleY = height / 2;
  const table = [0.18, 0.17, 0.15];

  void sample(double px, double py, int at) {
    // The ray through this pixel meets the leaning plane of the code.
    final dx = (px - middleX) / focal, dy = (py - middleY) / focal;
    final v0 = dy * far / (cosT - dy * sinT);
    final u0 = dx * (far + v0 * sinT);
    var u = u0 * cosA + v0 * sinA + modules / 2;
    final v = -u0 * sinA + v0 * cosA + modules / 2;
    if (shot.bend != 0) u += shot.bend * sin(v / modules * pi);
    if (u < 0 || v < 0 || u >= modules || v >= modules) {
      for (var c = 0; c < 3; c++) {
        light[at + c] += table[c] / 9;
      }
      return;
    }
    final column = u.floor() - 4, row = v.floor() - 4;
    final inside =
        column >= 0 && row >= 0 && column < grid.size && row < grid.size;
    final color = inside ? grid.argb[row * grid.size + column] & 0xFFFFFF : -1;
    final seen = colors[color == -1 ? 0xFFFFFF : color]!;
    for (var c = 0; c < 3; c++) {
      light[at + c] += seen[c] / 9;
    }
  }

  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final at = (y * width + x) * 3;
      for (var i = 0; i < 9; i++) {
        sample(x + (i % 3 + 0.5) / 3, y + (i ~/ 3 + 0.5) / 3, at);
      }
    }
  }
  _blur(light, width, height, shot.blur);

  final stride = width * 4 + 64;
  final out = Uint8List(stride * height);
  double gauss() {
    final u = 1 - random.nextDouble();
    return sqrt(-2 * log(u)) * cos(2 * pi * random.nextDouble());
  }

  // A table of noise is much faster than new noise for each value.
  final noise = Float32List.fromList([
    for (var i = 0; i < 1 << 16; i++) gauss(),
  ]);
  for (var y = 0; y < height; y++) {
    var n = random.nextInt(1 << 16);
    for (var x = 0; x < width; x++) {
      final shade = 1 - shot.uneven * (x / width + y / height) / 2;
      for (var c = 0; c < 3; c++) {
        final v = light[(y * width + x) * 3 + c] * shade * shot.light[c];
        // Shot noise grows with the root of the light, read noise is constant.
        final sigma = shot.noise * (sqrt(v) + 0.1);
        final seen = (v + sigma * noise[n++ & 0xFFFF]).clamp(0.0, 1.0);
        out[y * stride + x * 4 + 2 - c] = _srgbTable[(seen * 4096).round()];
      }
      out[y * stride + x * 4 + 3] = 255;
    }
  }
  if (shot.halfColor) _halveColor(out, width, height, stride);
  return Frame(out, width, height, stride);
}

/// The eight colors as the camera sees them in white light, in linear light.
Map<int, List<double>> _seenColors(CodeGrid grid, Shot shot) => {
  for (var i = 0; i < 8; i++)
    (i & 4 != 0 ? 0xFF0000 : 0) |
        (i & 2 != 0 ? 0xFF00 : 0) |
        (i & 1 != 0 ? 0xFF : 0): _seen([
      i >> 2 & 1,
      i >> 1 & 1,
      i & 1,
    ], shot),
};

List<double> _seen(List<int> bits, Shot shot) {
  final raw = [
    for (var c = 0; c < 3; c++)
      shot.isPrinted
          // The paper reflects 90 %, the surface of the ink adds 2 % glare.
          ? 0.02 +
                0.88 *
                    [
                      for (var k = 0; k < 3; k++)
                        bits[k] == 0 ? _inks[k][c] : 1.0,
                    ].reduce((a, b) => a * b)
          : 0.01 + 0.97 * bits[c],
  ];
  final sum = raw[0] + raw[1] + raw[2];
  final leak = shot.crossTalk / 2;
  return [
    for (var c = 0; c < 3; c++)
      raw[c] * (1 - shot.crossTalk) + (sum - raw[c]) * leak,
  ];
}

void _blur(Float32List light, int width, int height, double sigma) {
  if (sigma <= 0) return;
  final radius = (sigma * 3).ceil();
  final kernel = [
    for (var i = -radius; i <= radius; i++) exp(-i * i / (2 * sigma * sigma)),
  ];
  final total = kernel.reduce((a, b) => a + b);
  void pass(int count, int length, int lineStep, int step) {
    final line = Float32List(length);
    for (var i = 0; i < count; i++) {
      for (var c = 0; c < 3; c++) {
        final start = i * lineStep + c;
        for (var j = 0; j < length; j++) {
          line[j] = light[start + j * step];
        }
        for (var j = 0; j < length; j++) {
          var sum = 0.0;
          for (var k = -radius; k <= radius; k++) {
            sum += kernel[k + radius] * line[(j + k).clamp(0, length - 1)];
          }
          light[start + j * step] = sum / total;
        }
      }
    }
  }

  pass(height, width, width * 3, 3);
  pass(width, height, 3, width * 3);
}

/// Cameras send one color value for four pixels (YUV 4:2:0).
void _halveColor(Uint8List bgra, int width, int height, int stride) {
  final halfWidth = width ~/ 2, halfHeight = height ~/ 2;
  final cb = Float32List(halfWidth * halfHeight);
  final cr = Float32List(halfWidth * halfHeight);
  double luma(int at) =>
      0.299 * bgra[at + 2] + 0.587 * bgra[at + 1] + 0.114 * bgra[at];
  for (var y = 0; y < halfHeight * 2; y++) {
    for (var x = 0; x < halfWidth * 2; x++) {
      final at = y * stride + x * 4, l = luma(at);
      final half = (y >> 1) * halfWidth + (x >> 1);
      cb[half] += (bgra[at] - l) / 4;
      cr[half] += (bgra[at + 2] - l) / 4;
    }
  }
  for (var y = 0; y < height; y++) {
    final fy = ((y - 0.5) / 2).clamp(0.0, halfHeight - 1.001);
    for (var x = 0; x < width; x++) {
      final at = y * stride + x * 4, l = luma(at);
      final fx = ((x - 0.5) / 2).clamp(0.0, halfWidth - 1.001);
      final i = fy.floor() * halfWidth + fx.floor();
      final a = fx - fx.floor(), b = fy - fy.floor();
      double mix(Float32List v) =>
          (v[i] * (1 - a) + v[i + 1] * a) * (1 - b) +
          (v[i + halfWidth] * (1 - a) + v[i + halfWidth + 1] * a) * b;
      final blue = l + mix(cb), red = l + mix(cr);
      final green = (l - 0.299 * red - 0.114 * blue) / 0.587;
      bgra[at] = blue.round().clamp(0, 255);
      bgra[at + 1] = green.round().clamp(0, 255);
      bgra[at + 2] = red.round().clamp(0, 255);
    }
  }
}
