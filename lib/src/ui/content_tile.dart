import 'package:material_ui/material_ui.dart';

import 'content.dart';
import 'modules.dart';
import 'parts.dart';
import 'pictures.dart';
import 'safe_text.dart';
import 'theme.dart';

/// What a code says, with what can be done with it. With [asksFirst], nobody
/// vouches for it, so an address opens only after a question.
class ContentTile extends StatelessWidget {
  const ContentTile({super.key, required this.text, this.asksFirst = false});
  final String text;
  final bool asksFirst;

  @override
  Widget build(BuildContext context) {
    if (text.trim() == '') return const SizedBox.shrink();
    final content = Content.read(text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        switch (content) {
          LinkContent() => _Link(link: content, asksFirst: asksFirst),
          WifiContent() => _Wifi(wifi: content),
          ContactContent() => _Contact(contact: content),
          TextContent() => Tile(
            child: SelectableText(
              safeText(text),
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
        },
        if (hasHidden(text))
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Note(
              Icons.visibility_rounded,
              'This text has hidden characters. They are shown as \uFFFD.',
            ),
          ),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            TextButton.icon(
              icon: const Icon(Icons.copy_rounded),
              label: const Text('Copy'),
              onPressed: () async {
                await copyText(safeText(text));
                if (context.mounted) say(context, 'Copied.');
              },
            ),
            Builder(
              builder: (button) => TextButton.icon(
                icon: const Icon(Icons.ios_share_rounded),
                label: const Text('Share'),
                onPressed: () =>
                    PartsScope.read(context).pictures
                        .shareText(safeText(text), originOf(button)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Link extends StatelessWidget {
  const _Link({required this.link, required this.asksFirst});
  final LinkContent link;
  final bool asksFirst;

  Future<void> _open(BuildContext context) async {
    final parts = PartsScope.read(context);
    if (asksFirst || link.warnings.isNotEmpty) {
      final (_, name, _) = link.parts;
      final isSure = await confirm(
        context,
        title: link.isWeb ? 'Open this website?' : '$_verb?',
        text: [
          if (link.isWeb) 'It leads to $name.' else name,
          ...link.warnings,
          if (asksFirst) 'Nobody has checked who made this code.',
        ].join('\n\n'),
        yes: link.isWeb ? 'Open' : _verb,
      );
      if (!isSure) return;
    }
    if (!await parts.openLink(link.uri) && context.mounted) {
      say(context, 'This phone can’t open it. You can copy it instead.');
    }
  }

  String get _verb => switch (link.uri.scheme) {
    'tel' => 'Call',
    'mailto' => 'Write an email',
    _ => 'Open website',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (before, host, after) = link.parts;
    return Tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text.rich(
            TextSpan(
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              children: [
                TextSpan(text: before),
                TextSpan(
                  text: host,
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                TextSpan(text: after),
              ],
            ),
          ),
          for (final warning in link.warnings)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.warning_rounded,
                    color: theme.brightness == Brightness.light
                        ? careColor
                        : const Color(0xFFFFC27A),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(warning, style: theme.textTheme.bodyLarge),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 18),
          BigButton(
            label: _verb,
            icon: switch (link.uri.scheme) {
              'tel' => Icons.call_rounded,
              'mailto' => Icons.mail_rounded,
              _ => Icons.open_in_new_rounded,
            },
            onPressed: () => _open(context),
          ),
        ],
      ),
    );
  }
}

class _Wifi extends StatelessWidget {
  const _Wifi({required this.wifi});
  final WifiContent wifi;

  @override
  Widget build(BuildContext context) => Tile(
    title: 'Wi-Fi',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Field('Network', wifi.name),
        if (wifi.password case final password?) ...[
          _Field('Password', password),
          const SizedBox(height: 10),
          BigButton(
            label: 'Copy password',
            icon: Icons.copy_rounded,
            onPressed: () async {
              await copyText(password);
              if (context.mounted) {
                say(context, 'Copied. Now open Settings, then Wi-Fi.');
              }
            },
          ),
        ] else
          const _Field('Password', 'None. Others may see what you do there.'),
      ],
    ),
  );
}

class _Contact extends StatelessWidget {
  const _Contact({required this.contact});
  final ContactContent contact;

  @override
  Widget build(BuildContext context) => Tile(
    title: 'Contact',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Field('Name', contact.name),
        if (contact.phone != '') _Field('Phone', contact.phone),
        if (contact.email != '') _Field('Email', contact.email),
      ],
    ),
  );
}

class _Field extends StatelessWidget {
  const _Field(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: text.bodyMedium),
          SelectableText(
            safeLine(value),
            style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
