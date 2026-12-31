import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../core/envelope.dart';
import '../core/ml_dsa.dart';
import '../data/vault.dart';
import 'modules.dart';
import 'safe_text.dart';
import 'theme.dart';
import 'words.dart';

/// Lets the person compare the fingerprint and then trust the maker.
class IdentityTiles extends StatelessWidget {
  const IdentityTiles({super.key, required this.identity, required this.vault});
  final IdentityEnvelope identity;
  final Vault vault;

  Future<void> _trust(BuildContext context) async {
    final name = await askName(
      context,
      title: 'Trust this maker?',
      text:
          'Only do this if you compared the fingerprint. You will see this '
          'name on every genuine code they make.',
      yes: 'Trust',
      name: safeLine(identity.name),
      check: nameProblem,
    );
    if (name == null) return;
    await vault.trust(identity, name: safeLine(name));
    if (context.mounted) say(context, 'Added to your trusted issuers.');
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final keyId = keyIdOf(identity.algorithm, identity.publicKey);
    final known = vault.issuer(keyId);
    final name = safeLine(identity.name);
    final twin = sameNameOtherKey(vault.issuers, name, keyId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (known == null && twin != null) ...[
          Notice(
            color: badColor,
            icon: Icons.warning_rounded,
            title: 'Same name, different key',
            text:
                'You already trust another “${safeLine(twin.name)}”. This may '
                'be someone who pretends to be them.',
            isLarge: false,
          ),
          const SizedBox(height: 14),
        ],
        Tile(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('The maker typed this name', style: text.bodyMedium),
              const SizedBox(height: 4),
              Text(
                name,
                textScaler: titleScaler(context),
                style: text.headlineMedium,
              ),
              const SizedBox(height: 8),
              Text(
                'A name is not proof. Anyone can type any name.',
                style: text.bodyLarge,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        FingerprintTile(
          keyId: keyId,
          text:
              'Ask the person to open “My name and key” in their app, face to '
              'face or in a call. These letters and numbers must be the same '
              'on both phones.',
        ),
        const SizedBox(height: 14),
        if (known == null)
          BigButton(
            label: 'It matches, trust',
            icon: Icons.check_rounded,
            onPressed: () => _trust(context),
          )
        else
          Note(
            Icons.check_circle_rounded,
            known.isMe
                ? 'This is your own identity code.'
                : 'You trust this maker as “${safeLine(known.name)}”.',
          ),
      ],
    );
  }
}

/// A key as groups of letters and numbers.
class FingerprintTile extends StatelessWidget {
  const FingerprintTile({super.key, required this.keyId, required this.text});
  final Uint8List keyId;
  final String text;

  @override
  Widget build(BuildContext context) {
    final groups = fingerprint(keyId).split(' ');
    return Tile(
      title: 'Fingerprint',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            // Read letter by letter.
            label: groups.map((g) => g.split('').join(' ')).join(', '),
            excludeSemantics: true,
            child: Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                for (final group in groups)
                  Text(
                    group,
                    textScaler: titleScaler(context),
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      letterSpacing: 1.5,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(text, style: Theme.of(context).textTheme.bodyLarge),
        ],
      ),
    );
  }
}

/// A valid batch code, to be kept for checking its items.
class BatchTile extends StatelessWidget {
  const BatchTile({super.key, required this.batch, required this.vault});
  final BatchSignatureEnvelope batch;
  final Vault vault;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final isSaved = vault.batch(batch.keyId, batch.batchId) != null;
    final count = countOf(batch.count, 'code', 'codes');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Tile(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                safeLine(batch.name),
                textScaler: titleScaler(context),
                style: text.headlineMedium,
              ),
              const SizedBox(height: 8),
              Text(
                '$count, made on ${momentOf(context, batch.issuedAt)}',
                style: text.bodyMedium,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (isSaved)
          Note(
            Icons.check_circle_rounded,
            'Saved. Now you can scan the $count of this batch, also without '
            'internet.',
          )
        else
          BigButton(
            label: 'Save this batch',
            icon: Icons.download_done_rounded,
            onPressed: () => vault.addBatch(batch),
          ),
      ],
    );
  }
}
