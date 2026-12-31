import 'dart:math';
import 'dart:typed_data';

/// Pixels of a camera frame or photo: 4 bytes each, BGRA or RGBA.
class Pixels {
  const Pixels(
    this.bytes, {
    required this.width,
    required this.height,
    required this.rowStride,
    required this.bgra,
  });
  final Uint8List bytes;
  final int width;
  final int height;
  final int rowStride;
  final bool bgra;
}

/// Where a code is in the picture: its corners from the top left clockwise, as
/// x, y pairs, and how many modules it has on each side.
class CodePlace {
  const CodePlace(this.corners, this.modules);
  final List<double> corners;
  final int modules;

  /// Average pixels per module along the four sides.
  double get pixelsPerModule {
    var sum = 0.0;
    for (var i = 0; i < 4; i++) {
      final j = (i + 1) % 4;
      sum += sqrt(
        pow(corners[2 * i] - corners[2 * j], 2) +
            pow(corners[2 * i + 1] - corners[2 * j + 1], 2),
      );
    }
    return sum / 4 / modules;
  }
}

/// Tiles for measuring the local light, about this many modules wide.
const _tileModules = 13;

/// Samples per module and direction when looking for an alignment pattern.
const _fine = 4;

/// Tells the three layers of a color code apart.
///
/// It looks at the middle of every module. Everything is computed in linear
/// light, where blur and leaking channels are simple sums.
class ColorSplit {
  ColorSplit(this._pixels, CodePlace place)
    : modules = place.modules,
      _view = _squareToQuad(place.corners);

  final Pixels _pixels;
  final int modules;

  /// The perspective from the code, as a unit square, to the picture.
  final List<double> _view;

  /// Share of modules whose three channels differ clearly after correcting for
  /// the light. About 0 for black and white, up to 3/4 for a color code.
  late final double colorShare = _colorShare();

  /// How far the code is from where [_view] puts it, because paper bends.
  late final _Bend _bend = _findBend();

  /// The ways to tell the layers apart, the most promising first: for a screen
  /// and for ink on paper.
  late final List<Recipe> recipes = [
    for (final isInk in const [false, true])
      Recipe._(_Samples(_points, modules), isInk: isInk),
  ]..sort((a, b) => a.doubt.compareTo(b.doubt));

  /// The middles of the modules and of one module around them, evened out.
  late final Float32List _points = _evenOut(_readMiddles(_bend, 3));

  /// Adds the light at a point of the code, in modules, to [sum] at [to].
  void _look(double column, double row, Float32List sum, int to) {
    final m = _view, bytes = _pixels.bytes, stride = _pixels.rowStride;
    final maxX = _pixels.width - 1.001, maxY = _pixels.height - 1.001;
    final u = column / modules, v = row / modules;
    final w = 1 / (m[6] * u + m[7] * v + 1);
    var x = (m[0] * u + m[1] * v + m[2]) * w - 0.5;
    var y = (m[3] * u + m[4] * v + m[5]) * w - 0.5;
    // Written so that NaN also ends up inside the picture.
    x = x > 0 ? (x < maxX ? x : maxX) : 0;
    y = y > 0 ? (y < maxY ? y : maxY) : 0;
    final x0 = x.toInt(), y0 = y.toInt();
    final fx = x - x0, fy = y - y0;
    final a = (1 - fx) * (1 - fy), b = fx * (1 - fy);
    final c = (1 - fx) * fy, d = fx * fy;
    final red = _pixels.bgra ? 2 : 0;
    final p = y0 * stride + x0 * 4, q = p + stride;
    for (var i = 0; i < 3; i++) {
      final at = i == 0 ? red : (i == 1 ? 1 : 2 - red);
      sum[to + i] +=
          a * _linear[bytes[p + at]] +
          b * _linear[bytes[p + at + 4]] +
          c * _linear[bytes[q + at]] +
          d * _linear[bytes[q + at + 4]];
    }
  }

  /// The light in the middle of every module and of one module around them,
  /// from [n] x [n] points each.
  Float32List _readMiddles(_Bend? bend, int n) {
    final side = modules + 2;
    final out = Float32List(side * side * 3);
    var at = 0;
    for (var y = -1; y <= modules; y++) {
      for (var x = -1; x <= modules; x++, at += 3) {
        final column = x + 0.5 + (bend?.x(x, y) ?? 0);
        final row = y + 0.5 + (bend?.y(x, y) ?? 0);
        for (var i = 0; i < n * n; i++) {
          _look(
            column + (i % n - (n - 1) / 2) * 0.2,
            row + (i ~/ n - (n - 1) / 2) * 0.2,
            out,
            at,
          );
        }
      }
    }
    return out;
  }

  /// Looks for the alignment patterns near their expected places.
  _Bend _findBend() {
    final bend = _Bend(modules);
    final last = bend.lines.length - 1;
    for (var i = 0; i <= last; i++) {
      for (var j = 0; j <= last; j++) {
        // The three finder patterns are what the place was measured with.
        if (i == 0 && (j == 0 || j == last) || i == last && j == 0) continue;
        // Start where the neighbors suggest.
        var x = 0.0, y = 0.0, count = 0;
        for (final (a, b) in [(i - 1, j), (i, j - 1)]) {
          if (a < 0 || b < 0) continue;
          x += bend.xs[a * (last + 1) + b];
          y += bend.ys[a * (last + 1) + b];
          count++;
        }
        x /= count;
        y /= count;
        final found = _findPattern(
          bend.lines[j] + 0.5 + x,
          bend.lines[i] + 0.5 + y,
        );
        bend.xs[i * (last + 1) + j] = x + (found?.$1 ?? 0);
        bend.ys[i * (last + 1) + j] = y + (found?.$2 ?? 0);
      }
    }
    return bend;
  }

  /// The way in modules from a point to the best alignment pattern around it.
  (double, double)? _findPattern(double column, double row) {
    const reach = 2 * _fine, pattern = 5 * _fine;
    const side = pattern + 2 * reach;
    final patch = Float32List(side * side), light = Float32List(3);
    for (var i = 0; i < patch.length; i++) {
      light.fillRange(0, 3, 0);
      _look(
        column + (i % side - (side - 1) / 2) / _fine,
        row + (i ~/ side - (side - 1) / 2) / _fine,
        light,
        0,
      );
      patch[i] = light[0] + light[1] + light[2];
    }
    var best = 0.6, bestX = 0, bestY = 0;
    for (var dy = 0; dy <= 2 * reach; dy++) {
      for (var dx = 0; dx <= 2 * reach; dx++) {
        // How well the patch matches: 1 is perfect, 0 is chance.
        var sum = 0.0, squares = 0.0, product = 0.0;
        for (var y = 0; y < pattern; y++) {
          final from = (dy + y) * side + dx;
          for (var x = 0; x < pattern; x++) {
            final v = patch[from + x];
            sum += v;
            squares += v * v;
            product += v * _alignment[y * pattern + x];
          }
        }
        final spread = squares - sum * sum / (pattern * pattern);
        final match = product / sqrt(max(spread, 1e-9));
        if (match > best) {
          best = match;
          bestX = dx;
          bestY = dy;
        }
      }
    }
    if (best == 0.6) return null;
    return ((bestX - reach) / _fine, (bestY - reach) / _fine);
  }

  Float32List _evenOut(Float32List middles) {
    final local = _LocalLight(middles, modules);
    final tiles = local.tiles, side = modules + 2;
    final low = Float32List(tiles * 3), step = Float32List(tiles * 3);
    final out = Float32List(middles.length);
    double tileAt(int module) {
      final t = (module + 0.5) / modules * tiles - 0.5;
      return t > 0 ? (t < tiles - 1 ? t : tiles - 1.0) : 0;
    }

    for (var y = 0, at = 0; y < side; y++) {
      local.row(tileAt(y - 1), low, step);
      for (var x = 0; x < side; x++) {
        final t = tileAt(x - 1), t0 = t.toInt(), f = t - t0;
        final a = t0 * 3, b = t0 + 1 < tiles ? a + 3 : a;
        for (var c = 0; c < 3; c++, at++) {
          out[at] =
              (middles[at] - low[a + c] * (1 - f) - low[b + c] * f) *
              (step[a + c] * (1 - f) + step[b + c] * f);
        }
      }
    }
    return out;
  }

  /// Which modules of a layer are light, 1 for light and 0 for dark, row by
  /// row.
  Uint8List layer(int layer, Recipe recipe) {
    final w = recipe._weights[layer];
    final samples = _Samples(_points, modules, all: true);
    final out = Uint8List(modules * modules);
    for (var i = 0; i < out.length; i++) {
      if (samples.weigh(i, w) > 0) out[i] = 1;
    }
    return out;
  }

  double _colorShare() {
    final points = _evenOut(_readMiddles(null, 2));
    var count = 0;
    for (var i = 0; i < modules * modules; i++) {
      final at = ((i ~/ modules + 1) * (modules + 2) + i % modules + 1) * 3;
      final r = points[at], g = points[at + 1], b = points[at + 2];
      if (max(r, max(g, b)) - min(r, min(g, b)) > 0.4) count++;
    }
    return count / (modules * modules);
  }
}

/// How far the alignment patterns are from their expected places. In between it
/// is interpolated.
class _Bend {
  _Bend(int modules) : lines = _alignmentLines(modules);

  /// Columns and rows of the middles of the alignment patterns.
  final List<int> lines;
  late final Float32List xs = Float32List(lines.length * lines.length);
  late final Float32List ys = Float32List(lines.length * lines.length);

  double x(int column, int row) => _between(xs, column, row);
  double y(int column, int row) => _between(ys, column, row);

  double _between(Float32List values, int column, int row) {
    final n = lines.length;
    if (n == 0) return 0;
    var i = 0, j = 0;
    while (i < n - 2 && row > lines[i + 1]) {
      i++;
    }
    while (j < n - 2 && column > lines[j + 1]) {
      j++;
    }
    final fy = (row - lines[i]) / (lines[i + 1] - lines[i]);
    final fx = (column - lines[j]) / (lines[j + 1] - lines[j]);
    final at = i * n + j;
    return (values[at] * (1 - fx) + values[at + 1] * fx) * (1 - fy) +
        (values[at + n] * (1 - fx) + values[at + n + 1] * fx) * fy;
  }

  /// From the QR code standard. Version 1 has none.
  static List<int> _alignmentLines(int modules) {
    final version = (modules - 17) ~/ 4;
    if (version < 2) return const [];
    final count = version ~/ 7 + 2;
    final step = version == 32
        ? 26
        : (version * 4 + count * 2 + 1) ~/ (count * 2 - 2) * 2;
    return [6, for (var i = count - 2; i >= 0; i--) modules - 7 - i * step];
  }
}

/// An alignment pattern in [_fine] samples per module, with mean 0 and length 1.
final Float32List _alignment = () {
  const side = 5 * _fine;
  final light = [
    for (var i = 0; i < side * side; i++)
      switch (max(
        (i % side ~/ _fine - 2).abs(),
        (i ~/ side ~/ _fine - 2).abs(),
      )) {
        1 => 1.0,
        _ => 0.0,
      },
  ];
  const mean = 8 / 25;
  final length = sqrt(side * side * mean * (1 - mean));
  return Float32List.fromList([for (final v in light) (v - mean) / length]);
}();

/// How dark and light each channel is in every part of the code.
class _LocalLight {
  /// Measures the [middles] of the modules, with one module around them.
  _LocalLight(Float32List middles, int modules)
    : tiles = max(1, (modules / _tileModules).round()) {
    int edge(int tile) => tile * modules ~/ tiles + 1;
    for (var tile = 0; tile < tiles * tiles; tile++) {
      final column = tile % tiles, row = tile ~/ tiles;
      final fromX = edge(column), toX = edge(column + 1);
      final fromY = edge(row), toY = edge(row + 1);
      final values = Float32List((toX - fromX) * (toY - fromY));
      for (var c = 0; c < 3; c++) {
        var i = 0;
        for (var y = fromY; y < toY; y++) {
          for (var x = fromX; x < toX; x++) {
            values[i++] = middles[(y * (modules + 2) + x) * 3 + c];
          }
        }
        values.sort();
        final dark = values[values.length * 15 ~/ 100];
        final light = values[values.length * 85 ~/ 100];
        _low[tile * 3 + c] = dark;
        _step[tile * 3 + c] = light - dark;
      }
    }
    for (var c = 0; c < 3; c++) {
      var most = 0.002;
      for (var i = c; i < _step.length; i += 3) {
        most = max(most, _step[i]);
      }
      // A stain or glare has no contrast. Don't blow up its noise.
      for (var i = c; i < _step.length; i += 3) {
        _step[i] = 1 / max(_step[i], most * 0.12);
      }
    }
  }

  final int tiles;

  /// The dark level of red, green and blue in every tile.
  late final Float32List _low = Float32List(tiles * tiles * 3);

  /// 1 / (light level - dark level).
  late final Float32List _step = Float32List(tiles * tiles * 3);

  /// Blends the tiles above and below [tile].
  void row(double tile, Float32List low, Float32List step) {
    final above = tile.toInt(), below = min(above + 1, tiles - 1);
    final f = tile - above;
    for (var i = 0; i < tiles * 3; i++) {
      final a = above * tiles * 3 + i, b = below * tiles * 3 + i;
      low[i] = _low[a] * (1 - f) + _low[b] * f;
      step[i] = _step[a] * (1 - f) + _step[b] * f;
    }
  }
}

/// Numbers per module that decide about its layers: its own red, green and
/// blue, the sums of its four neighbors, and 1.
const _features = 7;

/// About 3000 modules to learn from, or all.
class _Samples {
  _Samples(Float32List points, int modules, {bool all = false}) {
    final step = all ? 1 : modules * modules ~/ 3000 + 1;
    count = (modules * modules - 1) ~/ step + 1;
    values = Float32List(count * _features);
    final down = (modules + 2) * 3;
    for (var i = 0; i < count; i++) {
      final x = i * step % modules, y = i * step ~/ modules;
      final at = ((y + 1) * (modules + 2) + x + 1) * 3;
      for (var c = 0; c < 3; c++) {
        final p = at + c;
        values[i * _features + c] = points[p];
        values[i * _features + 3 + c] =
            points[p - 3] + points[p + 3] + points[p - down] + points[p + down];
      }
      values[i * _features + 6] = 1;
    }
  }

  late final int count;
  late final Float32List values;

  /// The weighted sum of the numbers of sample [i].
  double weigh(int i, Float64List weights) {
    var sum = 0.0;
    for (var j = 0, at = i * _features; j < _features; j++) {
      sum += weights[j] * values[at + j];
    }
    return sum;
  }
}

/// One way to get the three layers back from the seen colors.
///
/// It first sorts the modules into the 8 colors by k-means. Then it learns, for
/// each layer, which weighted sum of a module and its neighbors tells dark from
/// light best. That undoes leaking channels and blur in one step, whatever the
/// screen, the ink or the lens.
class Recipe {
  Recipe._(_Samples samples, {required this.isInk}) {
    final kinds = _sortColors(samples, isInk);
    for (var round = 0; round < 2; round++) {
      final next = Uint8List(samples.count);
      var worst = 0.0;
      for (var layer = 0; layer < 3; layer++) {
        worst = max(worst, _learn(samples, kinds, layer, next));
      }
      kinds.setAll(0, next);
      doubt = worst;
    }
    // Real codes have about as many modules of each color.
    final counts = Int32List(8);
    for (final kind in kinds) {
      counts[kind]++;
    }
    for (final n in counts) {
      doubt += (n / samples.count - 1 / 8).abs() / 4;
    }
  }

  /// Whether the first guess was ink on paper, else light from a screen.
  final bool isInk;

  /// Lower is better: the average surprise in the worst layer.
  double doubt = 0;

  /// For each layer: the weights of the [_features].
  final List<Float64List> _weights = [
    for (var i = 0; i < 3; i++) Float64List(_features),
  ];

  /// Logistic regression by Newton's method. Marks in [next] what the result
  /// says about each sample. Returns the average loss.
  double _learn(_Samples samples, Uint8List kinds, int layer, Uint8List next) {
    final x = samples.values, w = _weights[layer];
    var loss = double.infinity;
    var good = Float64List.fromList(w);
    for (var step = 0; step < 8; step++) {
      final a = List.generate(_features, (i) => Float64List(_features + 1));
      var newLoss = 0.0;
      for (var i = 0, at = 0; i < samples.count; i++, at += _features) {
        final share = 1 / (1 + exp(-samples.weigh(i, w)));
        final isLight = kinds[i] >> layer & 1 == 1;
        final error = (isLight ? 1 : 0) - share;
        newLoss -= log(max(1 - error.abs(), 1e-9));
        final weight = share * (1 - share);
        for (var j = 0; j < _features; j++) {
          final row = a[j], v = x[at + j], vw = v * weight;
          for (var k = j; k < _features; k++) {
            row[k] += vw * x[at + k];
          }
          row[_features] += v * error;
        }
      }
      for (var j = 0; j < _features; j++) {
        for (var k = 0; k < j; k++) {
          a[j][k] = a[k][j];
        }
        // Keeps the weights finite when the layers are perfectly clear.
        a[j][j] += 0.3;
        a[j][_features] -= 0.3 * w[j];
      }
      final change = _solve(a);
      if (change == null) break;
      if (newLoss > loss) {
        // Newton's method went too far. Go halfway back.
        for (var j = 0; j < _features; j++) {
          w[j] = (w[j] + good[j]) / 2;
        }
        continue;
      }
      loss = newLoss;
      good = Float64List.fromList(w);
      for (var j = 0; j < _features; j++) {
        w[j] += change[j].clamp(-20.0, 20.0);
      }
    }
    w.setAll(0, good);
    for (var i = 0; i < samples.count; i++) {
      if (samples.weigh(i, w) > 0) next[i] |= 1 << layer;
    }
    return loss / samples.count;
  }
}

/// Sorts the samples into 8 colors by k-means. In the number of a color, bit i
/// is set if layer i is light.
Uint8List _sortColors(_Samples samples, bool isInk) {
  final count = samples.count, x = samples.values;
  // First guess: neighbors leak a little.
  final points = Float32List(count * 3);
  for (var i = 0; i < points.length; i++) {
    final at = i ~/ 3 * _features + i % 3;
    points[i] = 1.6 * x[at] - 0.15 * x[at + 3];
  }
  final colors = Float32List.fromList([
    for (var i = 0; i < 24; i++) (i ~/ 3 >> i % 3 & 1).toDouble(),
  ]);
  final kinds = Uint8List(count);
  for (var round = 0; round < 4; round++) {
    isInk ? _splitInks(points, kinds) : _kMeans(points, colors, kinds);
    if (round < 3) _removeNeighbors(samples, colors, kinds, points);
  }
  return kinds;
}

/// Sorts colors on paper. Cyan ink takes nearly all red light, so red is clear.
/// Magenta takes green, but cyan takes some too, so green is judged apart for
/// modules with and without cyan. Blue is taken by yellow, magenta and cyan.
void _splitInks(Float32List points, Uint8List kinds) {
  kinds.fillRange(0, kinds.length, 0);
  for (var layer = 0; layer < 3; layer++) {
    for (var group = 0; group < 1 << layer; group++) {
      final values = Float32List.fromList([
        for (var i = 0; i < kinds.length; i++)
          if (kinds[i] & (1 << layer) - 1 == group) points[i * 3 + layer],
      ])..sort();
      final border = _border(values);
      for (var i = 0; i < kinds.length; i++) {
        if (kinds[i] & (1 << layer) - 1 == group &&
            points[i * 3 + layer] > border) {
          kinds[i] |= 1 << layer;
        }
      }
    }
  }
}

/// The best border between a dark and a light half of the [sorted] values:
/// both halves should be as narrow as possible.
double _border(Float32List sorted) {
  if (sorted.isEmpty) return 0;
  var total = 0.0;
  for (final v in sorted) {
    total += v;
  }
  var best = 0, bestScore = -1.0, sum = 0.0;
  for (var i = 1; i < sorted.length; i++) {
    sum += sorted[i - 1];
    final difference = (total - sum) / (sorted.length - i) - sum / i;
    final score = difference * difference * i * (sorted.length - i);
    if (score > bestScore) {
      bestScore = score;
      best = i;
    }
  }
  return (sorted[best] + sorted[max(0, best - 1)]) / 2;
}

void _kMeans(Float32List points, Float32List colors, Uint8List kinds) {
  for (var round = 0; round < 3; round++) {
    final sum = Float64List(24), count = Int32List(8);
    for (var i = 0, at = 0; i < kinds.length; i++, at += 3) {
      final r = points[at], g = points[at + 1], b = points[at + 2];
      var best = 0, bestDistance = double.infinity;
      for (var k = 0; k < 24; k += 3) {
        final dr = r - colors[k],
            dg = g - colors[k + 1],
            db = b - colors[k + 2];
        final distance = dr * dr + dg * dg + db * db;
        if (distance < bestDistance) {
          bestDistance = distance;
          best = k;
        }
      }
      sum[best] += r;
      sum[best + 1] += g;
      sum[best + 2] += b;
      kinds[i] = best ~/ 3;
      count[kinds[i]]++;
    }
    for (var i = 0; i < 24; i++) {
      if (count[i ~/ 3] > 3) colors[i] = sum[i] / count[i ~/ 3];
    }
  }
}

/// Least squares: how much of the spread within each color comes from the
/// neighbors? Takes that part out of [points].
void _removeNeighbors(
  _Samples samples,
  Float32List colors,
  Uint8List kinds,
  Float32List points,
) {
  final count = samples.count, x = samples.values;
  for (var c = 0; c < 3; c++) {
    // Unknowns: the 8 colors in this channel, then the leak from the neighbors
    // in red, green and blue.
    final a = List.generate(11, (_) => Float64List(12));
    for (var i = 0, at = 0; i < count; i++, at += _features) {
      final kind = kinds[i], value = x[at + c];
      a[kind][kind] += 1;
      a[kind][11] += value;
      for (var j = 0; j < 3; j++) {
        final n = x[at + 3 + j];
        a[kind][8 + j] += n;
        a[8 + j][kind] += n;
        a[8 + j][11] += n * value;
        for (var k = 0; k < 3; k++) {
          a[8 + j][8 + k] += n * x[at + 3 + k];
        }
      }
    }
    for (var i = 0; i < 11; i++) {
      a[i][i] += 0.01;
    }
    final found = _solve(a);
    if (found == null) return;
    for (var i = 0, at = 0; i < count; i++, at += _features) {
      points[i * 3 + c] =
          x[at + c] -
          found[8] * x[at + 3] -
          found[9] * x[at + 4] -
          found[10] * x[at + 5];
    }
    for (var k = 0; k < 8; k++) {
      colors[k * 3 + c] = found[k];
    }
  }
}

final Float32List _linear = Float32List.fromList([
  for (var i = 0; i < 256; i++)
    i <= 10 ? i / 255 / 12.92 : pow((i / 255 + 0.055) / 1.055, 2.4).toDouble(),
]);

/// Solves linear equations, each row with its right side last. Null if there
/// is no single answer.
List<double>? _solve(List<List<double>> a) {
  final n = a.length;
  for (var i = 0; i < n; i++) {
    var best = i;
    for (var j = i + 1; j < n; j++) {
      if (a[j][i].abs() > a[best][i].abs()) best = j;
    }
    // Written so that NaN is refused too.
    if (!(a[best][i].abs() > 1e-9)) return null;
    final row = a[best];
    a[best] = a[i];
    a[i] = row;
    for (var j = 0; j < n; j++) {
      if (j == i) continue;
      final f = a[j][i] / row[i];
      for (var k = i; k <= n; k++) {
        a[j][k] -= f * row[k];
      }
    }
  }
  return [for (var i = 0; i < n; i++) a[i][n] / a[i][i]];
}

/// The perspective that puts the unit square on the four [corners].
List<double> _squareToQuad(List<double> corners) {
  const square = [0, 0, 1, 0, 1, 1, 0, 1];
  final equations = <List<double>>[];
  for (var i = 0; i < 4; i++) {
    final u = square[2 * i].toDouble(), v = square[2 * i + 1].toDouble();
    final x = corners[2 * i], y = corners[2 * i + 1];
    equations
      ..add([u, v, 1, 0, 0, 0, -u * x, -v * x, x])
      ..add([0, 0, 0, u, v, 1, -u * y, -v * y, y]);
  }
  return _solve(equations) ?? List.filled(8, 0);
}
