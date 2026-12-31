import 'dart:async';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';

/// One picture of the live camera.
class CameraFrame {
  const CameraFrame({
    required this.bytes,
    required this.width,
    required this.height,
    required this.rowStride,
    required this.isBgra,
  });
  final Uint8List bytes;
  final int width;
  final int height;
  final int rowStride;

  /// Otherwise only brightness, one byte per pixel.
  final bool isBgra;
}

enum CameraProblem { denied, missing, broken }

class CameraException4u implements Exception {
  const CameraException4u(this.problem);
  final CameraProblem problem;
}

/// The camera as the Scan tab needs it.
abstract class ScanCamera {
  /// Throws [CameraException4u]. The next frame comes only after [onFrame] is
  /// done with the last one.
  Future<void> start(Future<void> Function(CameraFrame) onFrame);

  /// Lets go of the camera for good.
  Future<void> stop();

  /// False if there is no light.
  Future<bool> setTorch(bool on);

  Widget preview();
}

/// The camera on the back of the phone.
class PhoneCamera extends ScanCamera {
  CameraController? _controller;
  var _isBusy = false;

  @override
  Future<void> start(Future<void> Function(CameraFrame) onFrame) async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        throw const CameraException4u(CameraProblem.missing);
      }
      final controller = _controller = CameraController(
        cameras.firstWhere(
          (c) => c.lensDirection == CameraLensDirection.back,
          orElse: () => cameras.first,
        ),
        // 1920 x 1080, enough for the fine color codes.
        ResolutionPreset.veryHigh,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.bgra8888,
      );
      await controller.initialize();
      await controller.startImageStream((image) => _pass(image, onFrame));
    } on CameraException catch (e) {
      throw CameraException4u(
        e.code.startsWith('CameraAccess')
            ? CameraProblem.denied
            : CameraProblem.broken,
      );
    }
  }

  Future<void> _pass(
    CameraImage image,
    Future<void> Function(CameraFrame) onFrame,
  ) async {
    if (_isBusy) return;
    _isBusy = true;
    try {
      final plane = image.planes.first;
      await onFrame(
        CameraFrame(
          bytes: plane.bytes,
          width: image.width,
          height: image.height,
          rowStride: plane.bytesPerRow,
          isBgra: image.format.group == ImageFormatGroup.bgra8888,
        ),
      );
    } finally {
      _isBusy = false;
    }
  }

  @override
  Future<void> stop() async {
    final controller = _controller;
    _controller = null;
    try {
      await controller?.dispose();
    } on CameraException {
      // It was already gone.
    }
  }

  @override
  Future<bool> setTorch(bool on) async {
    try {
      await _controller?.setFlashMode(on ? FlashMode.torch : FlashMode.off);
      return true;
    } on CameraException {
      return false;
    }
  }

  @override
  Widget preview() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return const SizedBox.shrink();
    }
    // Fills the block and cuts off what is too much.
    return LayoutBuilder(
      builder: (context, box) => FittedBox(
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(width: box.maxWidth, child: CameraPreview(controller)),
      ),
    );
  }
}
