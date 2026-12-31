import 'package:material_ui/material_ui.dart';

import 'create_batch_screen.dart';
import 'create_plain_screen.dart';
import 'create_signed_screen.dart';
import 'home_screen.dart';
import 'modules.dart';

/// The Create tab.
class CreatePage extends StatelessWidget {
  const CreatePage({super.key});

  @override
  Widget build(BuildContext context) => AppPage(
    title: 'Create',
    intro: 'What do you want to make?',
    top: const HomeTop(),
    children: [
      _Kind(
        icon: Icons.verified_outlined,
        title: 'Signed code',
        text:
            'Proves that you made it and that nobody changed it. For letters, '
            'certificates and labels. Others check it with this app.',
        screen: () => const CreateSignedScreen(),
      ),
      _Kind(
        icon: Icons.layers_outlined,
        title: 'Batch',
        text: 'Many small signed codes at once, for tickets or certificates.',
        screen: () => const CreateBatchScreen(),
      ),
      _Kind(
        icon: Icons.qr_code_2_rounded,
        title: 'Ordinary code',
        text:
            'A link, text, Wi-Fi or contact. Any phone can read it. It is '
            'not signed.',
        screen: () => const CreatePlainScreen(),
      ),
    ],
  );
}

class _Kind extends StatelessWidget {
  const _Kind({
    required this.icon,
    required this.title,
    required this.text,
    required this.screen,
  });
  final IconData icon;
  final String title;
  final String text;
  final Widget Function() screen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      child: Tile(
        onTap: () => openScreen<void>(context, screen()),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Icon(icon, size: 36, color: theme.colorScheme.primary),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textScaler: titleScaler(context),
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(text, style: theme.textTheme.bodyLarge),
          ],
        ),
      ),
    );
  }
}
