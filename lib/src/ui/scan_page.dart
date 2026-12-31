import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../color/code_reader.dart';
import 'camera.dart';
import 'home_screen.dart';
import 'modules.dart';
import 'parts.dart';
import 'result_screen.dart';
import 'scan_view.dart';
import 'scanned.dart';

/// The Scan tab: the live camera, and photos from the library.
class ScanPage extends StatefulWidget {
  const ScanPage({super.key});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> with WidgetsBindingObserver {
  late final AppParts _parts = PartsScope.read(context);
  late final CodeReader _reader = _parts.makeReader();

  /// The camera while it runs or starts.
  ScanCamera? _camera;
  var _isReady = false;
  CameraProblem? _problem;
  var _torch = false;
  var _isVisible = false;
  var _isInFront = true;
  var _isShowingResult = false;
  var _isReadingPhoto = false;
  double _progress = 0;

  /// Starting and stopping happen one after the other.
  Future<void> _queue = Future.value();

  /// The code of the last result, so that it doesn't open again at once while
  /// it is still in front of the camera.
  String? _lastCode;
  var _lastSeen = DateTime(0);

  Timer? _slow;
  var _isSlow = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  /// Off while another tab or screen covers this one.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isVisible = TickerMode.valuesOf(context).enabled;
    _update();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // "Inactive" is also the moment of the question about the camera.
    if (state == AppLifecycleState.inactive) return;
    _isInFront = state == AppLifecycleState.resumed;
    _update();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _slow?.cancel();
    final camera = _camera;
    _camera = null;
    _queue = _queue.then((_) => camera?.stop());
    super.dispose();
  }

  void _update() {
    final wanted = _isVisible && _isInFront && !_isShowingResult;
    if (wanted == (_camera != null)) return;
    if (!wanted) {
      final camera = _camera!;
      _camera = null;
      _queue = _queue.then((_) => camera.stop());
      _slow?.cancel();
      _reader.reset();
      _isReady = _torch = _isSlow = false;
      _progress = 0;
      if (mounted && _isVisible) setState(() {});
      return;
    }
    final camera = _camera = _parts.makeCamera();
    _queue = _queue.then((_) => _start(camera));
  }

  Future<void> _start(ScanCamera camera) async {
    if (camera != _camera) return;
    CameraProblem? problem;
    try {
      await camera.start((frame) => _look(camera, frame));
    } on CameraException4u catch (e) {
      problem = e.problem;
    }
    if (!mounted || camera != _camera) return;
    setState(() {
      _problem = problem;
      _isReady = problem == null;
    });
    if (problem == null) _waitForCode();
  }

  /// After a while without a code there is more advice.
  void _waitForCode() {
    _slow?.cancel();
    _slow = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _isSlow = true);
    });
  }

  Future<void> _look(ScanCamera camera, CameraFrame frame) async {
    if (camera != _camera) return;
    final result = await _reader.readPixels(
      frame.bytes,
      width: frame.width,
      height: frame.height,
      rowStride: frame.rowStride,
      bgra: frame.isBgra,
    );
    if (!mounted || camera != _camera) return;
    if (result == null) {
      if (_reader.progress != _progress) {
        setState(() => _progress = _reader.progress);
      }
      return;
    }
    _reader.reset();
    final scanned = Scanned.read(result);
    final now = _parts.clock();
    final isSame =
        scanned.id == _lastCode &&
        now.difference(_lastSeen) < const Duration(seconds: 2);
    _lastCode = scanned.id;
    _lastSeen = now;
    if (isSame) return;
    unawaited(HapticFeedback.mediumImpact());
    await _show(scanned);
    // It counts as seen until the camera looks again.
    _lastSeen = _parts.clock();
  }

  Future<void> _show(Scanned scanned) async {
    _isShowingResult = true;
    _update();
    await openScreen<void>(context, ResultScreen(scanned: scanned));
    _isShowingResult = false;
    if (mounted) _update();
  }

  Future<void> _choosePhoto() async {
    if (_isReadingPhoto) return;
    setState(() => _isReadingPhoto = true);
    ReadResult? result;
    var chosen = false;
    try {
      final photo = await _parts.pictures.pick();
      chosen = photo != null;
      // Its own reader, so that layers from the camera don't mix in.
      if (photo != null) result = await _parts.makeReader().readImage(photo);
    } on Exception {
      chosen = true;
    }
    if (!mounted) return;
    setState(() => _isReadingPhoto = false);
    if (result != null) {
      await _show(Scanned.read(result));
    } else if (chosen) {
      final again = await confirm(
        context,
        title: 'No code found',
        text:
            'Try a photo that is sharp and bright, with the whole code in it.',
        yes: 'Choose another',
      );
      if (again) await _choosePhoto();
    }
  }

  Future<void> _switchTorch() async {
    final camera = _camera;
    if (camera == null) return;
    final worked = await camera.setTorch(!_torch);
    if (!mounted || camera != _camera) return;
    if (worked) {
      setState(() => _torch = !_torch);
    } else {
      say(context, 'This phone has no light to switch on.');
    }
  }

  @override
  Widget build(BuildContext context) => ScanView(
    top: const HomeTop(),
    camera: _isReady ? _camera?.preview() : null,
    problem: _problem,
    progress: _progress,
    isSlow: _isSlow,
    torch: _torch,
    onTorch: _isReady ? _switchTorch : null,
    isReadingPhoto: _isReadingPhoto,
    onPhoto: _choosePhoto,
    onSettings: () => _parts.openLink(Uri.parse('app-settings:')),
  );
}
