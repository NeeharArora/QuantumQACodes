import 'package:material_ui/material_ui.dart';

import '../services/coffee.dart';
import '../services/shop.dart';

void _open(BuildContext context, Coffee coffee) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => CoffeeScreen(coffee: coffee)));

void _say(BuildContext context, String message) => ScaffoldMessenger.of(context)
  ..clearSnackBars()
  ..showSnackBar(SnackBar(content: Text(message)));

/// The way to [CoffeeScreen] from the menu and the settings.
class CoffeeTile extends StatelessWidget {
  const CoffeeTile({super.key, required this.coffee});

  final Coffee coffee;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      child: _Block(
        onTap: () => _open(context, coffee),
        child: Row(
          children: [
            const Icon(Icons.coffee_outlined, size: 24),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Buy me a coffee', style: theme.textTheme.titleMedium),
                  Text(
                    'Everything stays free without it',
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

/// One rounded block.
class _Block extends StatelessWidget {
  const _Block({this.onTap, required this.child});

  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surfaceContainerLow,
    borderRadius: BorderRadius.circular(20),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: child,
      ),
    ),
  );
}

/// A small white button for a bar.
class CoffeeButton extends StatelessWidget {
  const CoffeeButton({super.key, required this.coffee});

  final Coffee coffee;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.3,
    child: Semantics(
      button: true,
      label: 'Buy me a coffee',
      child: Material(
        color: Colors.white,
        elevation: 1.5,
        shape: const StadiumBorder(side: BorderSide(color: Color(0x1A000000))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _open(context, coffee),
          child: const Padding(
            padding: EdgeInsets.fromLTRB(13, 6, 16, 6),
            child: ExcludeSemantics(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.coffee_outlined, size: 23, color: _buttonInk),
                  SizedBox(width: 8),
                  Text(
                    'Buy me\na coffee',
                    style: TextStyle(
                      fontSize: 14,
                      height: 16 / 14,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -.1,
                      color: _buttonInk,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

const _buttonInk = Color(0xFF1C1C1E);

/// An optional thank-you. App Store rule 3.1.1 allows it as a purchase, and it
/// must not sound like a gift to a charity (3.2.2).
class CoffeeScreen extends StatefulWidget {
  const CoffeeScreen({super.key, required this.coffee});

  final Coffee coffee;

  @override
  State<CoffeeScreen> createState() => _CoffeeScreenState();
}

class _CoffeeScreenState extends State<CoffeeScreen> {
  bool _busy = false;
  bool _isThanked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.coffee.prices.load();
    });
  }

  /// Runs something in Apple's store. A problem becomes a message.
  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } on ShopException catch (e) {
      if (mounted) _say(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _buy(Coffee coffee) async {
    final outcome = await coffee.shop.buy();
    if (!mounted) return;
    switch (outcome) {
      case BuyOutcome.bought:
        setState(() => _isThanked = true);
      case BuyOutcome.pending:
        _say(context, 'Thank you! This needs approval first.');
      case BuyOutcome.cancelled:
    }
  }

  @override
  Widget build(BuildContext context) {
    final coffee = widget.coffee;
    return Scaffold(
      appBar: AppBar(toolbarHeight: 48),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (_, box) => SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 26),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: Padding(
                // The eye sees the middle a little higher.
                padding: const EdgeInsets.only(top: 16, bottom: 64),
                child: ListenableBuilder(
                  listenable: coffee.prices,
                  builder: (context, _) => Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_isThanked) ..._thanks(coffee) else ..._ask(coffee),
                      if (coffee.shop.isSimulated)
                        const _Small('Test version: no real purchase is made.'),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _ask(Coffee coffee) => [
    const _Cup(),
    const _Headline('Buy me a coffee'),
    const _Story(
      'Making, scanning, signing and checking codes is free, without ads. If '
      'the app helps you, you can say thank you with a coffee.',
    ),
    if (coffee.prices.offer?.problem case final problem?)
      ..._problem(problem, coffee)
    else ...[
      FilledButton(
        onPressed: _canBuy(coffee) ? () => _run(() => _buy(coffee)) : null,
        child: Text(switch (coffee.prices.offer?.price) {
          null => 'Getting the price…',
          _ when _busy => 'One moment…',
          final price => 'Buy a coffee for $price',
        }, textAlign: TextAlign.center),
      ),
      const _Small(
        'One payment through your Apple Account. It needs internet, doesn’t '
        'renew and doesn’t unlock anything.',
      ),
    ],
  ];

  List<Widget> _thanks(Coffee coffee) => [
    const _Cup(),
    const _Headline('Thank you!'),
    const _Story('Your coffee helps keep Color QR 4u free for everyone.'),
    FilledButton(
      onPressed: () => Navigator.of(context).pop(),
      child: const Text('Back to the app', textAlign: TextAlign.center),
    ),
    if (coffee.prices.offer?.price case final price?) ...[
      const SizedBox(height: 10),
      _LightButton(
        label: _busy ? 'One moment…' : 'Buy another for $price',
        onPressed: _canBuy(coffee) ? () => _run(() => _buy(coffee)) : null,
      ),
    ],
  ];

  /// Takes the place of the button while the coffee can't be bought.
  List<Widget> _problem(OfferProblem problem, Coffee coffee) {
    final prices = coffee.prices;
    return [
      _Block(
        child: Text(switch (problem) {
          OfferProblem.noAnswer =>
            'The coffee is the only part that needs internet, because Apple '
                'handles the payment. Please connect and try again. '
                'Everything else works offline.',
          OfferProblem.notOffered =>
            'The App Store does not offer the coffee right now. Please look '
                'again later.',
          OfferProblem.notAllowed =>
            'Purchases are off on this iPhone. You can allow them in the '
                'iPhone Settings, under Screen Time.',
        }, style: Theme.of(context).textTheme.bodyLarge),
      ),
      const SizedBox(height: 10),
      _LightButton(
        label: prices.isRetrying ? 'Asking…' : 'Try again',
        onPressed: prices.isRetrying ? null : prices.retry,
      ),
      if (prices.offer?.detail case final detail?) _Small(detail),
    ];
  }

  bool _canBuy(Coffee coffee) =>
      !_busy && coffee.prices.offer?.isComplete == true;
}

class _Headline extends StatelessWidget {
  const _Headline(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      textAlign: TextAlign.center,
      textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.6),
      style: Theme.of(context).textTheme.headlineMedium,
    ),
  );
}

class _Story extends StatelessWidget {
  const _Story(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10, bottom: 24),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.bodyLarge,
    ),
  );
}

class _Small extends StatelessWidget {
  const _Small(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 14, 12, 0),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontSize: 13.5),
    ),
  );
}

class _LightButton extends StatelessWidget {
  const _LightButton({required this.label, required this.onPressed});
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: colors.surfaceContainerLow,
        foregroundColor: colors.onSurface,
      ),
      onPressed: onPressed,
      child: Text(label, textAlign: TextAlign.center),
    );
  }
}

/// Our own drawing: steam in the three colors of a color code, and the corner
/// square of a QR code on the cup.
class _Cup extends StatelessWidget {
  const _Cup();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Center(
      child: CustomPaint(
        size: const Size.square(150),
        painter: _CupPainter(
          // Dark blue is hard to see on a black page.
          Theme.of(context).brightness == Brightness.dark
              ? const Color(0xFF6C8CFF)
              : const Color(0xFF1D2F6F),
        ),
      ),
    ),
  );
}

class _CupPainter extends CustomPainter {
  const _CupPainter(this.cup);
  final Color cup;

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn on a square of 120 by 120.
    canvas.scale(size.width / 120);
    final fill = Paint()..color = cup;
    Paint line(Color color, double width) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;

    for (final (x, y, h, color) in [
      (42.0, 14.0, 21.0, const Color(0xFFE5383B)),
      (60.0, 10.0, 24.0, const Color(0xFF2BA84A)),
      (78.0, 14.0, 21.0, const Color(0xFF2F7BFF)),
    ]) {
      canvas.drawPath(
        Path()
          ..moveTo(x, y)
          ..relativeCubicTo(-7, h * .38, 7, h * .57, 0, h),
        line(color, 5),
      );
    }
    RRect square(double size) => RRect.fromRectAndRadius(
      Rect.fromCircle(center: const Offset(59, 73), radius: size / 2),
      Radius.circular(size * .16),
    );
    canvas
      ..drawArc(
        const Rect.fromLTWH(82, 54, 28, 28),
        -1.8,
        3.6,
        false,
        line(cup, 8),
      )
      ..drawRRect(
        RRect.fromLTRBAndCorners(
          24,
          46,
          94,
          102,
          bottomLeft: const Radius.circular(24),
          bottomRight: const Radius.circular(24),
        ),
        fill,
      )
      ..drawRRect(square(35), Paint()..color = const Color(0xFFFFFFFF))
      ..drawRRect(square(25), fill)
      ..drawRRect(square(15), Paint()..color = const Color(0xFFFFFFFF))
      ..drawLine(
        const Offset(16, 110),
        const Offset(102, 110),
        line(const Color(0xFFB9C4E6), 6),
      );
  }

  @override
  bool shouldRepaint(_CupPainter old) => old.cup != cup;
}
