import 'package:material_ui/material_ui.dart';

import 'modules.dart';

typedef IntroPage = ({IconData icon, String title, String text});

const introPages = <IntroPage>[
  (
    icon: Icons.verified_rounded,
    title: 'Is this code real?',
    text:
        'Scan a signed code, and the app tells you who made it and whether '
        'someone changed it. It works without internet.',
  ),
  (
    icon: Icons.draw_rounded,
    title: 'Sign your own codes',
    text:
        'Make codes for letters, tickets and certificates. They hold a '
        'digital signature that is designed to resist quantum computers.',
  ),
  (
    icon: Icons.handshake_rounded,
    title: 'You decide who to trust',
    text:
        'Scan a maker’s identity code once and compare the fingerprint. '
        'From then on you can check all their codes.',
  ),
];

/// The first pictures of the app. They can be skipped.
class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen> {
  final _pages = PageController();
  var _page = 0;

  bool get _isLast => _page == introPages.length - 1;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _next() {
    if (_isLast) return widget.onDone();
    if (wantsCalm(context)) return _pages.jumpToPage(_page + 1);
    _pages.nextPage(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Narrow(
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Visibility.maintain(
                    visible: !_isLast,
                    child: TextButton(
                      onPressed: widget.onDone,
                      child: const Text('Skip'),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: PageView(
                  controller: _pages,
                  onPageChanged: (page) => setState(() => _page = page),
                  children: [for (final page in introPages) _Page(page: page)],
                ),
              ),
              Semantics(
                label: 'Page ${_page + 1} of ${introPages.length}',
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < introPages.length; i++)
                      Container(
                        width: i == _page ? 26 : 9,
                        height: 9,
                        margin: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: i == _page
                              ? colors.primary
                              : colors.outlineVariant,
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _next,
                    child: Text(_isLast ? 'Start' : 'Next'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Page extends StatelessWidget {
  const _Page({required this.page});
  final IntroPage page;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
        child: Column(
          children: [
            _Layers(icon: page.icon),
            const SizedBox(height: 34),
            Semantics(
              header: true,
              child: Text(
                page.title,
                textAlign: TextAlign.center,
                textScaler: titleScaler(context),
                style: text.headlineMedium,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              page.text,
              textAlign: TextAlign.center,
              style: text.bodyLarge?.copyWith(fontSize: 19),
            ),
          ],
        ),
      ),
    );
  }
}

/// Three layers of color, like in a color code.
class _Layers extends StatelessWidget {
  const _Layers({required this.icon});
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    Widget square(Color color, double x, double y) => Positioned(
      left: x,
      top: y,
      child: Container(
        width: 112,
        height: 112,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(28),
        ),
      ),
    );
    return SizedBox(
      width: 160,
      height: 160,
      child: Stack(
        children: [
          square(const Color(0xFFFF5A4F), 0, 0),
          square(const Color(0xFF1FB573), 24, 24),
          square(const Color(0xFF2743D9), 48, 48),
          Positioned(
            left: 48,
            top: 48,
            child: SizedBox.square(
              dimension: 112,
              child: Icon(icon, size: 62, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}
