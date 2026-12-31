import 'dart:math';
import 'dart:typed_data';

import 'package:color_qr/src/color/color_layer.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _random(int length, int seed) {
  final random = Random(seed);
  return Uint8List.fromList([
    for (var i = 0; i < length; i++) random.nextInt(256),
  ]);
}

void main() {
  test('layers join to the envelope in any order', () {
    for (final length in [0, 1, 2, 3, 4, 100, 2801]) {
      final envelope = _random(length, length);
      final set = LayerSet();
      final layers = splitLayers(envelope);
      for (final layer in [2, 0, 1]) {
        expect(set.join(), isNull);
        expect(isLayer(layers[layer]), isTrue);
        set.add(layers[layer]);
      }
      expect(set.join(), envelope);
    }
  });

  test('a layer of another code starts over', () {
    final a = splitLayers(_random(100, 1)), b = splitLayers(_random(100, 2));
    final set = LayerSet()
      ..add(a[0])
      ..add(a[1])
      ..add(b[2]);
    expect(set.found, 1);
    expect(set.has(2), isTrue);
  });

  test('layers with a faked set id are thrown away', () {
    final a = splitLayers(_random(100, 1)), b = splitLayers(_random(100, 2));
    b[2].setRange(4, 8, a[0], 4);
    final set = LayerSet()
      ..add(a[0])
      ..add(a[1])
      ..add(b[2]);
    expect(set.join(), isNull);
    expect(set.found, 0);
  });

  test('refuses anything that is not a layer', () {
    final layer = splitLayers(_random(100, 1))[0];
    expect(isLayer(Uint8List(0)), isFalse);
    expect(isLayer(layer.sublist(0, 7)), isFalse);
    expect(isLayer(Uint8List(5000)..setAll(0, layer)), isFalse);
    for (final (index, value) in [(0, 0), (1, 0), (2, 2), (3, 3)]) {
      expect(isLayer(Uint8List.fromList(layer)..[index] = value), isFalse);
    }
  });
}
