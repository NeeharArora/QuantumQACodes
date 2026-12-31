import 'dart:async';
import 'dart:isolate';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import 'color_layer.dart';
import 'color_split.dart';
import 'frame_scanner.dart';

/// What a code says: [text] of an ordinary QR code, or an [envelope].
class ReadResult {
  const ReadResult({this.text, this.envelope, this.isColor = false});
  final String? text;
  final Uint8List? envelope;
  final bool isColor;
}

/// Reads ordinary QR codes and color codes from camera frames and photos.
///
/// The three layers of a color code may come from different frames. All heavy
/// work happens in the background.
class CodeReader {
  /// Longer sides of photos are scaled down to this.
  static const _maxPhotoSide = 4096;

  /// Larger pictures are refused: a small file can claim to be gigabytes.
  static const _maxPhotoPixels = 128000000;

  var _found = LayerSet();
  var _frames = 0;
  var _isBusy = false;

  /// The share of layers found so far: 0, 1/3, 2/3 or 1.
  double get progress => _found.found / 3;

  /// Forgets the layers found so far, also those of a frame still being read.
  void reset() => _found = LayerSet();

  /// Reads a camera frame with 4 bytes per pixel, BGRA or RGBA. [bytes] may be
  /// reused as soon as this returns its future. While a frame is being read,
  /// further frames are skipped and give null.
  Future<ReadResult?> readPixels(
    Uint8List bytes, {
    required int width,
    required int height,
    required int rowStride,
    required bool bgra,
  }) async {
    if (_isBusy ||
        width < 21 ||
        height < 21 ||
        rowStride < width * 4 ||
        bytes.length < rowStride * (height - 1) + width * 4) {
      return null;
    }
    _isBusy = true;
    try {
      return await _scan(
        Pixels(
          bytes,
          width: width,
          height: height,
          rowStride: rowStride,
          bgra: bgra,
        ),
        // Light codes on dark are rare, so not every frame looks for them.
        tryInvert: _frames++ % 3 == 2,
      );
    } finally {
      _isBusy = false;
    }
  }

  /// Reads a photo or screenshot: JPEG, PNG and what else the phone knows.
  /// Null if there is no code or [fileBytes] is not a picture.
  Future<ReadResult?> readImage(Uint8List fileBytes) async {
    final pixels = await _decode(fileBytes);
    return pixels == null ? null : _scan(pixels, tryInvert: true);
  }

  Future<ReadResult?> _scan(Pixels pixels, {required bool tryInvert}) async {
    // The last code is complete, so this is a new one.
    if (_found.found == 3) reset();
    final found = _found;
    final reply = await _Worker.run(pixels, found.layers, tryInvert);
    // Unless someone called reset in the meantime.
    if (reply != null && identical(found, _found)) {
      _found = LayerSet(reply.layers);
    }
    return reply?.result;
  }

  /// The engine decodes in its own threads, scales down on the way and turns
  /// the picture upright.
  static Future<Pixels?> _decode(Uint8List fileBytes) async {
    ui.ImageDescriptor? descriptor;
    ui.Codec? codec;
    ui.Image? image;
    try {
      final buffer = await ui.ImmutableBuffer.fromUint8List(fileBytes);
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      final width = descriptor.width, height = descriptor.height;
      if (width * height > _maxPhotoPixels) return null;
      final scale = min(1.0, _maxPhotoSide / max(width, height));
      codec = await descriptor.instantiateCodec(
        targetWidth: scale < 1 ? max(1, (width * scale).round()) : null,
        targetHeight: scale < 1 ? max(1, (height * scale).round()) : null,
      );
      image = (await codec.getNextFrame()).image;
      final data = await image.toByteData();
      if (data == null || image.width < 21 || image.height < 21) return null;
      return Pixels(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        width: image.width,
        height: image.height,
        rowStride: image.width * 4,
        bgra: false,
      );
    } on Exception {
      return null;
    } finally {
      image?.dispose();
      codec?.dispose();
      descriptor?.dispose();
    }
  }
}

typedef _Request = ({
  int id,
  TransferableTypedData bytes,
  int width,
  int height,
  int rowStride,
  bool bgra,
  List<Uint8List?> layers,
  bool tryInvert,
});

typedef _Reply = ({int id, ReadResult? result, List<Uint8List?> layers});

/// The background isolate of all readers. It starts with the first picture and
/// stays, because starting takes longer than reading a frame.
class _Worker {
  _Worker._(this._requests);

  static Future<_Worker>? _shared;

  final SendPort _requests;
  final Map<int, Completer<_Reply?>> _waiting = {};
  int _nextId = 0;

  /// Null if the picture could not be read because something broke.
  static Future<_Reply?> run(
    Pixels pixels,
    List<Uint8List?> layers,
    bool tryInvert,
  ) async {
    // Copied before the first pause: the camera may reuse its buffer.
    final bytes = TransferableTypedData.fromList([pixels.bytes]);
    final _Worker worker;
    try {
      worker = await (_shared ??= _start());
    } catch (_) {
      _shared = null;
      rethrow;
    }
    final id = worker._nextId++;
    final waiting = worker._waiting[id] = Completer();
    worker._requests.send((
      id: id,
      bytes: bytes,
      width: pixels.width,
      height: pixels.height,
      rowStride: pixels.rowStride,
      bgra: pixels.bgra,
      layers: layers,
      tryInvert: tryInvert,
    ));
    return waiting.future;
  }

  static Future<_Worker> _start() async {
    final started = Completer<_Worker>();
    final port = ReceivePort('code reader');
    late final _Worker worker;
    port.listen((message) {
      switch (message) {
        case SendPort():
          worker = _Worker._(message);
          started.complete(worker);
        case _Reply():
          worker._waiting.remove(message.id)?.complete(message);
        default:
          // The isolate is gone. The next picture starts a new one.
          port.close();
          _shared = null;
          for (final waiting in worker._waiting.values) {
            waiting.complete(null);
          }
      }
    });
    await Isolate.spawn(
      _main,
      port.sendPort,
      debugName: 'code reader',
      onExit: port.sendPort,
    );
    return started.future;
  }

  static void _main(SendPort replies) {
    final port = ReceivePort('pictures');
    replies.send(port.sendPort);
    // One picture at a time.
    var last = Future<void>.value();
    port.listen((message) {
      final request = message as _Request;
      last = last.then((_) async => replies.send(await _answer(request)));
    });
  }

  static Future<_Reply> _answer(_Request request) async {
    final found = LayerSet(request.layers);
    ReadResult? result;
    try {
      final bytes = request.bytes.materialize().asUint8List();
      if (!request.bgra) _paintTransparentWhite(bytes);
      result = await scanPixels(
        Pixels(
          bytes,
          width: request.width,
          height: request.height,
          rowStride: request.rowStride,
          bgra: request.bgra,
        ),
        found,
        tryInvert: request.tryInvert,
      );
    } catch (error, stack) {
      // A broken picture must not end the scan. The next frame comes soon.
      debugPrint('Reading a picture failed: $error\n$stack');
    }
    return (id: request.id, result: result, layers: found.layers);
  }

  /// Codes on a transparent background are meant to be seen on white.
  static void _paintTransparentWhite(Uint8List rgba) {
    for (var i = 3; i < rgba.length; i += 4) {
      final missing = 255 - rgba[i];
      if (missing == 0) continue;
      for (var c = i - 3; c < i; c++) {
        rgba[c] = min(255, rgba[c] + missing);
      }
    }
  }
}
