import 'package:material_ui/material_ui.dart';

import '../app.dart';
import 'coffee_screen.dart';
import 'identity_screen.dart';
import 'info_screens.dart';
import 'modules.dart';
import 'parts.dart';
import 'safe_text.dart';
import 'saved_screens.dart';

/// Everything that is not needed every day.
class MenuScreen extends StatelessWidget {
  const MenuScreen({super.key});

  Future<void> _erase(BuildContext context) async {
    final vault = PartsScope.read(context).vault;
    final isSure = await confirm(
      context,
      title: 'Erase everything?',
      text:
          'This removes your name and key, your codes, the makers you trust, '
          'the batches and the scans. You can’t undo it, and nobody can bring '
          'your key back.',
      yes: 'Erase',
      isRisky: true,
    );
    if (!isSure) return;
    try {
      await vault.eraseAll();
      if (context.mounted) say(context, 'Everything is erased.');
    } on Exception {
      if (context.mounted) {
        say(context, 'Not everything could be erased. Please try again.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final parts = PartsScope.of(context);
    final vault = parts.vault;
    void open(Widget screen) => openScreen<void>(context, screen);
    return AppPage(
      title: 'Menu',
      children: [
        LinkTile(
          icon: Icons.badge_outlined,
          label: 'My name and key',
          detail: switch (vault.me) {
            null => 'For signing codes',
            final me => safeLine(me.name),
          },
          onTap: () => open(const IdentityScreen()),
        ),
        LinkTile(
          icon: Icons.verified_user_outlined,
          label: 'Trusted issuers',
          detail: vault.issuers.isEmpty
              ? 'None yet'
              : '${vault.issuers.length}',
          onTap: () => open(const IssuersScreen()),
        ),
        LinkTile(
          icon: Icons.layers_outlined,
          label: 'Batches',
          detail: vault.batches.isEmpty
              ? 'None yet'
              : '${vault.batches.length}',
          onTap: () => open(const BatchesScreen()),
        ),
        CoffeeTile(coffee: parts.coffee),
        LinkTile(
          icon: Icons.lightbulb_outline_rounded,
          label: 'How it works',
          onTap: () => open(const HowItWorksScreen()),
        ),
        LinkTile(
          icon: Icons.lock_outline_rounded,
          label: 'Privacy',
          onTap: () => open(const PrivacyScreen()),
        ),
        LinkTile(
          icon: Icons.help_outline_rounded,
          label: 'Support',
          onTap: () => open(const SupportScreen()),
        ),
        LinkTile(
          icon: Icons.article_outlined,
          label: 'Sources and licenses',
          onTap: () => showLicensePage(
            context: context,
            applicationName: appName,
            applicationLegalese:
                'QR Code is a registered trademark of DENSO WAVE INCORPORATED.',
          ),
        ),
        LinkTile(
          icon: Icons.delete_outline_rounded,
          label: 'Erase everything',
          color: Theme.of(context).colorScheme.error,
          onTap: () => _erase(context),
        ),
        const Note(
          Icons.info_outline_rounded,
          'QR Code is a registered trademark of DENSO WAVE INCORPORATED.',
        ),
      ],
    );
  }
}
