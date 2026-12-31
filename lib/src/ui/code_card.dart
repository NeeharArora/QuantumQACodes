import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../color/code_image.dart';
import 'make_codes.dart';
import 'modules.dart';
import 'parts.dart';
import 'pictures.dart';

/// A code on white, with the buttons to save and to share it.
class CodeCard extends StatefulWidget {
  const CodeCard({super.key, required this.source, required this.name});
  final CodeSource source;
  final String name;

  @override
  State<CodeCard> createState() => _CodeCardState();
}

class _CodeCardState extends State<CodeCard> {
  late final AppParts _parts = PartsScope.read(context);
  CodeGrid? _grid;
  String? _busy;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final grid = await _parts.work(gridJob(widget.source));
    if (mounted) setState(() => _grid = grid);
  }

  Future<void> _run(String busy, Future<String?> Function() action) async {
    setState(() => _busy = busy);
    String? message;
    try {
      message = await action();
    } on Exception {
      message = 'That did not work. Please try again.';
    }
    if (!mounted) return;
    setState(() => _busy = null);
    if (message != null) say(context, message);
  }

  Future<void> _save() => _run('Saving…', () async {
    final png = await _parts.work(pictureJob(widget.source, 1600));
    return await _parts.pictures.save(png, fileName(widget.name)) ??
        'Saved to Photos.';
  });

  Future<void> _share(BuildContext button) {
    final origin = originOf(button);
    return _run('One moment…', () async {
      await _parts.pictures.share(
        [fileName(widget.name)],
        (_) => _parts.work(pictureJob(widget.source, 1600)),
        origin,
      );
      return null;
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: CodePicture(grid: _grid, label: 'Code: ${widget.name}'),
        ),
      ),
      const SizedBox(height: 14),
      BigButton(
        label: 'Save to Photos',
        icon: Icons.download_rounded,
        busy: _busy,
        onPressed: _grid == null ? null : _save,
      ),
      const SizedBox(height: 10),
      Builder(
        builder: (button) => BigButton(
          label: 'Share the picture',
          icon: Icons.ios_share_rounded,
          isLight: true,
          onPressed: _grid == null || _busy != null
              ? null
              : () => _share(button),
        ),
      ),
    ],
  );
}

/// Draws a code with sharp edges: each module gets the same whole number of
/// pixels of the screen. Always on white, also in dark mode.
class CodePicture extends StatelessWidget {
  const CodePicture({super.key, required this.grid, required this.label});
  final CodeGrid? grid;
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: label,
    child: AspectRatio(
      aspectRatio: 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
        child: switch (grid) {
          null => const Center(
            child: Icon(
              Icons.hourglass_empty_rounded,
              size: 40,
              color: Color(0xFF526077),
            ),
          ),
          final grid => RepaintBoundary(
            child: CustomPaint(
              painter: _GridPainter(
                grid,
                MediaQuery.devicePixelRatioOf(context),
              ),
            ),
          ),
        },
      ),
    ),
  );
}

class _GridPainter extends CustomPainter {
  const _GridPainter(this.grid, this.density);
  final CodeGrid grid;
  final double density;

  @override
  void paint(Canvas canvas, Size size) {
    final pixels = size.shortestSide * density;
    // Four empty modules on each side belong to a code.
    final module = math.max(1, pixels ~/ (grid.size + 8));
    final start = (pixels - module * grid.size) ~/ 2;
    canvas.scale(1 / density);
    final paint = Paint()..isAntiAlias = false;
    for (var row = 0; row < grid.size; row++) {
      for (var from = 0, to = 0; from < grid.size; from = to) {
        final color = grid.argb[row * grid.size + from];
        while (to < grid.size && grid.argb[row * grid.size + to] == color) {
          to++;
        }
        if (color == 0xFFFFFFFF) continue;
        canvas.drawRect(
          Rect.fromLTWH(
            (start + from * module).toDouble(),
            (start + row * module).toDouble(),
            ((to - from) * module).toDouble(),
            module.toDouble(),
          ),
          paint..color = Color(color),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) =>
      old.grid != grid || old.density != density;
}
