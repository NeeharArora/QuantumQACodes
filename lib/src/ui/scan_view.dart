import 'package:material_ui/material_ui.dart';

import 'camera.dart';
import 'modules.dart';
import 'theme.dart';

/// How the Scan tab looks.
class ScanView extends StatelessWidget {
  const ScanView({
    super.key,
    required this.top,
    required this.camera,
    required this.problem,
    required this.progress,
    required this.isSlow,
    required this.torch,
    required this.onTorch,
    required this.isReadingPhoto,
    required this.onPhoto,
    required this.onSettings,
  });

  final Widget top;

  /// The live picture, or null while there is none.
  final Widget? camera;
  final CameraProblem? problem;
  final double progress;
  final bool isSlow;
  final bool torch;
  final VoidCallback? onTorch;
  final bool isReadingPhoto;
  final VoidCallback onPhoto;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Narrow(
      child: LayoutBuilder(
        builder: (context, box) {
          // With large text or little room the page scrolls.
          final isTight =
              box.maxHeight < 480 ||
              MediaQuery.textScalerOf(context).scale(1) > 1.4;
          final finder = problem == null
              ? _Finder(camera: camera, torch: torch, onTorch: onTorch)
              : _Trouble(problem: problem!, onSettings: onSettings);
          final column = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              top,
              const SizedBox(height: 14),
              if (isTight)
                problem == null
                    ? SizedBox(
                        height: box.maxWidth.clamp(260, 420),
                        child: finder,
                      )
                    : finder
              else
                Expanded(child: finder),
              if (problem == null) ...[
                const SizedBox(height: 16),
                _Hint(progress: progress, isSlow: isSlow),
              ],
              const SizedBox(height: 16),
              BigButton(
                label: 'Choose a photo',
                icon: Icons.photo_library_outlined,
                busy: isReadingPhoto ? 'Looking for a code…' : null,
                isLight: problem == null,
                onPressed: onPhoto,
              ),
            ],
          );
          const edges = EdgeInsets.fromLTRB(20, 10, 20, 16);
          return isTight
              ? SingleChildScrollView(padding: edges, child: column)
              : Padding(padding: edges, child: column);
        },
      ),
    ),
  );
}

class _Finder extends StatelessWidget {
  const _Finder({
    required this.camera,
    required this.torch,
    required this.onTorch,
  });
  final Widget? camera;
  final bool torch;
  final VoidCallback? onTorch;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(28),
    child: ColoredBox(
      color: const Color(0xFF0B0E15),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (camera case final camera?)
            Semantics(label: 'Camera picture', child: camera),
          const IgnorePointer(
            child: Padding(
              padding: EdgeInsets.all(26),
              child: Center(
                child: AspectRatio(
                  aspectRatio: 1,
                  child: CustomPaint(painter: _Corners()),
                ),
              ),
            ),
          ),
          if (onTorch != null)
            Positioned(
              right: 12,
              bottom: 12,
              child: IconButton.filled(
                tooltip: torch ? 'Turn the light off' : 'Turn the light on',
                isSelected: torch,
                iconSize: 26,
                padding: const EdgeInsets.all(13),
                style: IconButton.styleFrom(
                  backgroundColor: torch ? Colors.white : Colors.black54,
                  foregroundColor: torch ? Colors.black : Colors.white,
                ),
                icon: Icon(
                  torch
                      ? Icons.flashlight_on_rounded
                      : Icons.flashlight_off_rounded,
                ),
                onPressed: onTorch,
              ),
            ),
        ],
      ),
    ),
  );
}

/// Four white corners show where the code belongs.
class _Corners extends CustomPainter {
  const _Corners();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xE6FFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    const long = 34.0, round = Radius.circular(18);
    for (var i = 0; i < 4; i++) {
      canvas
        ..save()
        ..translate(i % 2 * size.width, i ~/ 2 * size.height)
        ..scale(i % 2 == 0 ? 1 : -1, i ~/ 2 == 0 ? 1 : -1)
        ..drawPath(
          Path()
            ..moveTo(0, long)
            ..lineTo(0, 18)
            ..arcToPoint(const Offset(18, 0), radius: round)
            ..lineTo(long, 0),
          paint,
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_Corners old) => false;
}

/// What to do now, and how much of a color code is read.
class _Hint extends StatelessWidget {
  const _Hint({required this.progress, required this.isSlow});
  final double progress;
  final bool isSlow;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final found = (progress * 3).round();
    final (title, detail) = found > 0
        ? ('Color code: $found of 3 parts read', 'Almost there. Hold still.')
        : isSlow
        ? (
            'Move closer and hold still',
            'The whole code must be in the frame. In the dark, turn on the '
                'light.',
          )
        : ('Point at a code', 'It opens by itself.');
    return Semantics(
      liveRegion: true,
      child: Column(
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            textScaler: titleScaler(context),
            style: text.titleLarge,
          ),
          const SizedBox(height: 4),
          Text(detail, textAlign: TextAlign.center, style: text.bodyMedium),
          if (found > 0)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < 3; i++)
                    Container(
                      width: 44,
                      height: 10,
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      foregroundDecoration: i < found
                          ? BoxDecoration(
                              color: goodColor,
                              borderRadius: BorderRadius.circular(5),
                            )
                          : null,
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Without a camera the photos still work.
class _Trouble extends StatelessWidget {
  const _Trouble({required this.problem, required this.onSettings});
  final CameraProblem problem;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final (icon, title, detail) = switch (problem) {
      CameraProblem.denied => (
        Icons.no_photography_outlined,
        'The camera is off',
        'To scan, allow the camera for this app in the iPhone Settings. Camera '
            'pictures are read on this phone and never leave it.',
      ),
      CameraProblem.missing => (
        Icons.videocam_off_outlined,
        'No camera here',
        'This device has no camera the app can use. You can still read a code '
            'from a photo.',
      ),
      CameraProblem.broken => (
        Icons.videocam_off_outlined,
        'The camera did not start',
        'Another app may be using it. Close that app and come back. You can '
            'still read a code from a photo.',
      ),
    };
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 20),
        child: Column(
          children: [
            Icon(icon, size: 72),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              textScaler: titleScaler(context),
              style: text.headlineMedium,
            ),
            const SizedBox(height: 12),
            Text(detail, textAlign: TextAlign.center, style: text.bodyLarge),
            if (problem == CameraProblem.denied)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: TextButton(
                  onPressed: onSettings,
                  child: const Text('Open Settings'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
