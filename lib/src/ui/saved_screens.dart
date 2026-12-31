import 'package:material_ui/material_ui.dart';

import '../core/envelope.dart';
import '../data/issuer.dart';
import 'info_screens.dart';
import 'modules.dart';
import 'parts.dart';
import 'safe_text.dart';
import 'trust_tiles.dart';
import 'words.dart';

/// The people and groups whose codes this phone can check.
class IssuersScreen extends StatelessWidget {
  const IssuersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final issuers = PartsScope.of(context).vault.issuers;
    return AppPage(
      title: 'Trusted issuers',
      intro: issuers.isEmpty
          ? 'Nobody yet. Add the people and groups whose codes you want to '
                'check.'
          : 'This phone can check the codes of these makers.',
      rowCount: issuers.length,
      rows: (context, i) => LinkTile(
        icon: Icons.verified_user_outlined,
        label: safeLine(issuers[i].name),
        detail: 'Added on ${dayOf(context, issuers[i].addedAt)}',
        onTap: () =>
            openScreen<void>(context, _IssuerScreen(issuer: issuers[i])),
      ),
      children: [
        LinkTile(
          icon: Icons.person_add_alt_rounded,
          label: 'How to add a maker',
          onTap: () => openScreen<void>(context, const HowToTrustScreen()),
        ),
      ],
    );
  }
}

class _IssuerScreen extends StatelessWidget {
  const _IssuerScreen({required this.issuer});
  final Issuer issuer;

  Future<void> _forget(BuildContext context) async {
    final vault = PartsScope.read(context).vault;
    final isSure = await confirm(
      context,
      title: 'Stop trusting ${safeLine(issuer.name)}?',
      text:
          'Their codes will show as “Unknown issuer”. Their batches are '
          'removed too. You can add them again with their identity code.',
      yes: 'Stop trusting',
      isRisky: true,
    );
    if (!isSure) return;
    await vault.forget(issuer);
    if (context.mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AppPage(
    title: safeLine(issuer.name),
    intro: 'Added on ${dayOf(context, issuer.addedAt)}',
    children: [
      FingerprintTile(
        keyId: issuer.keyId,
        text: 'The maker sees the same one under “My name and key”.',
      ),
      Note(Icons.key_rounded, '${issuer.algorithm.label}, $signedWith.'),
      _RemoveButton('Stop trusting', () => _forget(context)),
    ],
  );
}

/// The batches whose items this phone can check.
class BatchesScreen extends StatelessWidget {
  const BatchesScreen({super.key});

  Future<void> _remove(
    BuildContext context,
    BatchSignatureEnvelope batch,
  ) async {
    final vault = PartsScope.read(context).vault;
    final isSure = await confirm(
      context,
      title: 'Remove ${safeLine(batch.name)}?',
      text:
          'To check its items again, you would have to scan the batch code '
          'once more.',
      yes: 'Remove',
      isRisky: true,
    );
    if (isSure) await vault.removeBatch(batch);
  }

  @override
  Widget build(BuildContext context) {
    final vault = PartsScope.of(context).vault;
    final batches = vault.batches;
    return AppPage(
      title: 'Batches',
      intro: batches.isEmpty
          ? 'None yet. Scan the color code of a batch, and this phone can '
                'check its items, also without internet.'
          : 'This phone can check the items of these batches.',
      rowCount: batches.length,
      rows: (context, i) {
        final batch = batches[i];
        final issuer = vault.issuer(batch.keyId);
        return Tile(
          title: safeLine(batch.name),
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${countOf(batch.count, 'code', 'codes')} by '
                '${issuer == null ? 'an unknown issuer' : safeLine(issuer.name)}'
                '\nMade on ${dayOf(context, batch.issuedAt)}',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              _RemoveButton('Remove', () => _remove(context, batch)),
            ],
          ),
        );
      },
    );
  }
}

class _RemoveButton extends StatelessWidget {
  const _RemoveButton(this.label, this.onPressed);
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
    style: TextButton.styleFrom(
      foregroundColor: Theme.of(context).colorScheme.error,
      padding: const EdgeInsets.symmetric(horizontal: 4),
    ),
    onPressed: onPressed,
    child: Text(label),
  );
}
