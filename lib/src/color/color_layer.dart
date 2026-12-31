import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Magic 2, version, layer, set id 4.
const layerHeaderBytes = 8;

/// The most bytes in one QR code.
const _maxLayerBytes = 2953;

/// The three QR codes of a color code, as bytes. See docs/format.md.
List<Uint8List> splitLayers(Uint8List envelope) {
  final setId = sha256.convert(envelope).bytes.sublist(0, 4);
  final partBytes = (envelope.length + 2) ~/ 3;
  return [
    for (var layer = 0; layer < 3; layer++)
      Uint8List.fromList([
        0x63, 0x51, 1, layer, //
        ...setId,
        ...envelope.skip(layer * partBytes).take(partBytes),
      ]),
  ];
}

/// Whether [bytes] has the shape of one layer of a color code.
bool isLayer(Uint8List bytes) =>
    bytes.length >= layerHeaderBytes &&
    bytes.length <= _maxLayerBytes &&
    bytes[0] == 0x63 &&
    bytes[1] == 0x51 &&
    bytes[2] == 1 &&
    bytes[3] < 3;

/// The layers found so far. They may come from several camera frames.
class LayerSet {
  LayerSet([List<Uint8List?>? layers])
    : _layers = layers ?? List.filled(3, null);

  final List<Uint8List?> _layers;

  List<Uint8List?> get layers => List.of(_layers);
  int get found => _layers.nonNulls.length;
  bool has(int layer) => _layers[layer] != null;

  void clear() => _layers.fillRange(0, 3, null);

  /// Adds a layer that passed [isLayer]. A layer of another code starts over.
  void add(Uint8List layer) {
    final other = _layers.nonNulls.firstOrNull;
    var same = true;
    for (var i = 4; other != null && i < layerHeaderBytes; i++) {
      if (other[i] != layer[i]) same = false;
    }
    if (!same) clear();
    _layers[layer[3]] = layer;
  }

  /// The envelope once all layers are there. If they don't belong together,
  /// they are thrown away and the result is null.
  Uint8List? join() {
    if (found < 3) return null;
    final envelope = Uint8List.fromList([
      for (final layer in _layers) ...layer!.skip(layerHeaderBytes),
    ]);
    final hash = sha256.convert(envelope).bytes;
    for (var i = 0; i < 4; i++) {
      if (hash[i] != _layers.first![4 + i]) {
        clear();
        return null;
      }
    }
    return envelope;
  }
}
