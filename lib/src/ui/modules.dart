import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// The building blocks that every screen is made from.

/// A short message near the bottom.
void say(BuildContext context, String message) => ScaffoldMessenger.of(context)
  ..clearSnackBars()
  ..showSnackBar(SnackBar(content: Text(message)));

/// Whether the person asked for less movement on the screen.
bool wantsCalm(BuildContext context) =>
    MediaQuery.reduceMotionOf(context) ||
    MediaQuery.disableAnimationsOf(context);

Future<T?> openScreen<T>(BuildContext context, Widget screen) =>
    Navigator.of(context).push(MaterialPageRoute<T>(builder: (_) => screen));

/// Titles grow less than the text, so that long words stay whole.
TextScaler titleScaler(BuildContext context) =>
    MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.6);

/// A question with a clear yes and no.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String text,
  required String yes,
  bool isRisky = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(title, textScaler: titleScaler(context)),
        content: Text(text, style: Theme.of(context).textTheme.bodyLarge),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: isRisky
                ? TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  )
                : null,
            onPressed: () => Navigator.pop(context, true),
            child: Text(yes),
          ),
        ],
      ),
    ) ??
    false;

/// Explains a problem until the person has read it.
Future<void> explain(
  BuildContext context, {
  required String title,
  required String text,
}) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    scrollable: true,
    title: Text(title, textScaler: titleScaler(context)),
    content: Text(text, style: Theme.of(context).textTheme.bodyLarge),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('OK'),
      ),
    ],
  ),
);

/// Asks for a name. Null if the person changed their mind.
Future<String?> askName(
  BuildContext context, {
  required String title,
  required String text,
  required String yes,
  required String name,
  required String? Function(String) check,
}) => showDialog<String>(
  context: context,
  builder: (_) =>
      _NameDialog(title: title, text: text, yes: yes, name: name, check: check),
);

class _NameDialog extends StatefulWidget {
  const _NameDialog({
    required this.title,
    required this.text,
    required this.yes,
    required this.name,
    required this.check,
  });
  final String title, text, yes, name;
  final String? Function(String) check;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.name);
  String? _problem;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _finish() {
    final name = _name.text.trim();
    final problem = widget.check(name);
    if (problem == null) return Navigator.pop(context, name);
    setState(() => _problem = problem);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.title, textScaler: titleScaler(context)),
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.text, style: Theme.of(context).textTheme.bodyLarge),
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(labelText: 'Name', errorText: _problem),
          onSubmitted: (_) => _finish(),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      TextButton(onPressed: _finish, child: Text(widget.yes)),
    ],
  );
}

/// Keeps the content readable on an iPad.
class Narrow extends StatelessWidget {
  const Narrow({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 640),
      child: child,
    ),
  );
}

/// A screen with a large title and a column of tiles. A long list goes in
/// [rows], because only the rows in view are built.
class AppPage extends StatelessWidget {
  const AppPage({
    super.key,
    required this.title,
    this.intro,
    this.children = const [],
    this.rowCount = 0,
    this.rows,
    this.footer,
    this.top,
  });

  final String title;
  final String? intro;
  final List<Widget> children;
  final int rowCount;
  final Widget Function(BuildContext, int)? rows;
  final Widget? footer;

  /// Takes the place of the bar with the back button.
  final Widget? top;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final head = [
      if (top case final top?)
        Padding(padding: const EdgeInsets.only(bottom: 14), child: top),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Semantics(
          header: true,
          child: Text(
            title,
            textScaler: titleScaler(context),
            style: text.headlineMedium,
          ),
        ),
      ),
      if (intro case final intro?)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
          child: Text(
            intro,
            style: text.bodyLarge?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      const SizedBox(height: 22),
      for (final child in children)
        Padding(padding: const EdgeInsets.only(bottom: 14), child: child),
    ];
    return Scaffold(
      appBar: top == null ? AppBar(toolbarHeight: 48) : null,
      body: SafeArea(
        // Without a footer the page scrolls on under the home indicator.
        bottom: footer != null,
        child: Narrow(
          child: Column(
            children: [
              Expanded(
                child: ListView.builder(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: EdgeInsets.fromLTRB(
                    20,
                    top == null ? 4 : 10,
                    20,
                    28 +
                        (footer == null
                            ? MediaQuery.paddingOf(context).bottom
                            : 0),
                  ),
                  itemCount: 1 + rowCount,
                  itemBuilder: (context, i) => i == 0
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: head,
                        )
                      : Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: rows!(context, i - 1),
                        ),
                ),
              ),
              if (footer case final footer?)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  // It always takes room, so it leaves some for the page.
                  child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 2,
                    child: SizedBox(width: double.infinity, child: footer),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One rounded block.
class Tile extends StatelessWidget {
  const Tile({
    super.key,
    this.title,
    this.onTap,
    this.color,
    this.padding = const EdgeInsets.all(20),
    required this.child,
  });

  final String? title;
  final VoidCallback? onTap;
  final Color? color;
  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: color ?? Theme.of(context).colorScheme.surfaceContainerLow,
    borderRadius: BorderRadius.circular(22),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: padding,
        child: title == null
            ? child
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      title!,
                      textScaler: titleScaler(context),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  const SizedBox(height: 10),
                  child,
                ],
              ),
      ),
    ),
  );
}

/// A block with a title and plain words.
class TextTile extends StatelessWidget {
  const TextTile(this.title, this.text, {super.key});
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Tile(
    title: title,
    child: Text(text, style: Theme.of(context).textTheme.bodyLarge),
  );
}

/// A small remark with an icon.
class Note extends StatelessWidget {
  const Note(this.icon, this.text, {super.key});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          size: 20,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
        ),
      ],
    ),
  );
}

/// A small tile that opens another screen.
class LinkTile extends StatelessWidget {
  const LinkTile({
    super.key,
    required this.icon,
    required this.label,
    this.detail,
    this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String? detail;
  final Color? color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      child: Tile(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Row(
          children: [
            Icon(icon, size: 24, color: color ?? theme.colorScheme.primary),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.titleMedium?.copyWith(color: color),
                  ),
                  if (detail case final detail?)
                    Text(detail, style: theme.textTheme.bodyMedium),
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

/// Round buttons to choose one thing from.
class Pills<T> extends StatelessWidget {
  const Pills({
    super.key,
    required this.options,
    required this.chosen,
    required this.onChosen,
  });

  final Map<T, String> options;
  final T chosen;

  /// Null while nothing can be chosen.
  final ValueChanged<T>? onChosen;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final MapEntry(:key, :value) in options.entries)
          Semantics(
            button: true,
            selected: key == chosen,
            child: Material(
              color: key == chosen
                  ? colors.primary
                  : colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(22),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onChosen == null ? null : () => onChosen!(key),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 11,
                    ),
                    child: Text(
                      value,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: key == chosen
                            ? colors.onPrimary
                            : colors.onSurface,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// The large button of a screen. While [busy], it says so.
class BigButton extends StatelessWidget {
  const BigButton({
    super.key,
    required this.label,
    this.icon,
    this.busy,
    this.isLight = false,
    required this.onPressed,
  });

  final String label;
  final IconData? icon;

  /// What is going on, or null.
  final String? busy;
  final bool isLight;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return FilledButton(
      style: isLight
          ? FilledButton.styleFrom(
              backgroundColor: colors.surfaceContainerHighest,
              foregroundColor: colors.onSurface,
            )
          : null,
      onPressed: busy == null ? onPressed : null,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (busy != null && !wantsCalm(context))
            const Padding(
              padding: EdgeInsets.only(right: 12),
              child: SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
            )
          else if (icon case final icon?
              when busy == null &&
                  MediaQuery.textScalerOf(context).scale(1) < 2)
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Icon(icon, size: 22),
            ),
          Flexible(child: Text(busy ?? label, textAlign: TextAlign.center)),
        ],
      ),
    );
  }
}

/// A solid block with an icon and big words, never color alone.
class Notice extends StatelessWidget {
  const Notice({
    super.key,
    required this.color,
    required this.icon,
    required this.title,
    required this.text,
    this.isLarge = true,
  });

  final Color color;
  final IconData icon;
  final String title;
  final String text;
  final bool isLarge;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      liveRegion: isLarge,
      child: Tile(
        color: color,
        padding: EdgeInsets.all(isLarge ? 24 : 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: isLarge ? 56 : 32, color: onVerdict),
            SizedBox(height: isLarge ? 14 : 8),
            Semantics(
              header: true,
              child: Text(
                title,
                textScaler: titleScaler(context),
                style: (isLarge ? style.headlineMedium : style.titleLarge)
                    ?.copyWith(color: onVerdict),
              ),
            ),
            const SizedBox(height: 8),
            Text(text, style: style.bodyLarge?.copyWith(color: onVerdict)),
          ],
        ),
      ),
    );
  }
}
