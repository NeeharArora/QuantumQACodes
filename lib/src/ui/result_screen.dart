import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/envelope.dart';
import '../core/verifier.dart';
import '../data/issuer.dart';
import 'content_tile.dart';
import 'info_screens.dart';
import 'modules.dart';
import 'parts.dart';
import 'safe_text.dart';
import 'scanned.dart';
import 'theme.dart';
import 'trust_tiles.dart';
import 'verdict.dart';
import 'words.dart';

/// Whether a scanned code can be trusted, and what it says.
class ResultScreen extends StatefulWidget {
  const ResultScreen({super.key, required this.scanned});
  final Scanned scanned;

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  late final AppParts _parts = PartsScope.read(context);
  late final Envelope? _envelope = widget.scanned.envelope;
  CheckResult? _result;

  /// When this phone had seen this genuine code before.
  DateTime? _before;
  var _showsAnyway = false;

  @override
  void initState() {
    super.initState();
    final envelope = _envelope;
    if (envelope == null) return;
    final now = _parts.clock();
    final result = _result = check(envelope, trust: _parts.vault, now: now);
    final hash = result.codeHash;
    if (result.status != CheckStatus.genuine || hash == null) return;
    _before = _parts.vault.firstScan(hash);
    if (_before == null) {
      // After this frame, because the vault redraws the screens.
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => unawaited(_parts.vault.markScanned(hash, now)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final text = widget.scanned.text;
    final issuer = result?.issuer;
    final issuerName = issuer == null ? null : safeLine(issuer.name);
    final verdict = result != null
        ? verdictFor(result.status, issuerName)
        : text != null
        ? verdictFor(CheckStatus.notSigned, null)
        : unreadable;
    return AppPage(
      title: 'Result',
      footer: FilledButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Done'),
      ),
      children: [
        Notice(
          color: verdict.color,
          icon: verdict.icon,
          title: verdict.title,
          text: verdict.text,
        ),
        if (text != null) ContentTile(text: text, asksFirst: true),
        if (result != null) ..._signed(result.status, issuer),
      ],
    );
  }

  List<Widget> _signed(CheckStatus status, Issuer? issuer) {
    final envelope = _envelope!;
    final claims = claimsOf(envelope);
    final vault = PartsScope.of(context).vault;
    return switch (status) {
      CheckStatus.genuine => [
        if (_before case final before?)
          Notice(
            color: careColor,
            icon: Icons.warning_rounded,
            title: 'Already scanned on this phone',
            text:
                'First scan: '
                '${momentOf(context, before)}. If it is a ticket, someone may '
                'have used it already.',
            isLarge: false,
          ),
        _IssuerTile(issuer: issuer!),
        _ClaimsTile(claims: claims!),
        ContentTile(text: claims.content),
        const Note(
          Icons.copy_rounded,
          'A photocopy of a genuine code also shows as genuine. This phone '
          'only knows the scans it made itself.',
        ),
        _Details(envelope: envelope),
      ],
      CheckStatus.expired => [
        _IssuerTile(issuer: issuer!),
        _ClaimsTile(claims: claims!, isExpired: true),
        ContentTile(text: claims.content, asksFirst: true),
        _Details(envelope: envelope),
      ],
      CheckStatus.changed =>
        claims == null
            ? const []
            : _showsAnyway
            ? [
                TextTile(
                  'Don’t trust this text',
                  [
                    safeLine(claims.title),
                    safeText(claims.content),
                  ].where((s) => s != '').join('\n'),
                ),
              ]
            : [
                Center(
                  child: TextButton(
                    onPressed: () => setState(() => _showsAnyway = true),
                    child: const Text(
                      'Show what it says anyway',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ],
      CheckStatus.unknownIssuer => [
        LinkTile(
          icon: Icons.person_add_alt_rounded,
          label: 'How to add the maker',
          detail: 'You need their identity code',
          onTap: () => openScreen<void>(context, const HowToTrustScreen()),
        ),
        if (claims != null) ...[
          _ClaimsTile(claims: claims, isProven: false),
          ContentTile(text: claims.content, asksFirst: true),
        ],
        _Details(envelope: envelope),
      ],
      CheckStatus.needsBatch => [
        if (claims != null) ...[
          _ClaimsTile(claims: claims, isProven: false),
          ContentTile(text: claims.content, asksFirst: true),
        ],
        _Details(envelope: envelope),
      ],
      CheckStatus.identity => [
        IdentityTiles(identity: envelope as IdentityEnvelope, vault: vault),
      ],
      CheckStatus.batchSignature => [
        BatchTile(batch: envelope as BatchSignatureEnvelope, vault: vault),
        _Details(envelope: envelope),
      ],
      CheckStatus.notSigned => const [],
    };
  }
}

/// The name that the person of this phone gave the maker, in large letters.
class _IssuerTile extends StatelessWidget {
  const _IssuerTile({required this.issuer});
  final Issuer issuer;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Made by', style: text.bodyMedium),
          const SizedBox(height: 4),
          Text(
            safeLine(issuer.name),
            textScaler: titleScaler(context),
            style: text.headlineMedium,
          ),
          if (issuer.isMe) Text('This is you.', style: text.bodyMedium),
        ],
      ),
    );
  }
}

class _ClaimsTile extends StatelessWidget {
  const _ClaimsTile({
    required this.claims,
    this.isProven = true,
    this.isExpired = false,
  });
  final Claims claims;
  final bool isProven;
  final bool isExpired;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final title = safeLine(claims.title);
    return Tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!isProven) ...[
            Text('It says, but this is not proven:', style: text.bodyMedium),
            const SizedBox(height: 6),
          ],
          if (title != '') ...[
            Text(
              title,
              textScaler: titleScaler(context),
              style: text.titleLarge,
            ),
            const SizedBox(height: 8),
          ],
          Text(
            'Made on ${momentOf(context, claims.issuedAt)}',
            style: text.bodyMedium,
          ),
          Text(
            switch (claims.expiresAt) {
              null => 'No end date',
              final end when isExpired => 'Ended ${momentOf(context, end)}',
              final end => 'Valid until ${momentOf(context, end)}',
            },
            style: text.bodyMedium?.copyWith(
              fontWeight: isExpired ? FontWeight.w700 : null,
            ),
          ),
        ],
      ),
    );
  }
}

/// For those who want to know exactly.
class _Details extends StatelessWidget {
  const _Details({required this.envelope});
  final Envelope envelope;

  @override
  Widget build(BuildContext context) {
    final (algorithm, keyId) = switch (envelope) {
      SignedEnvelope(:final algorithm, :final keyId) ||
      BatchItemEnvelope(:final algorithm, :final keyId) ||
      BatchSignatureEnvelope(
        :final algorithm,
        :final keyId,
      ) => (algorithm, keyId),
      _ => (null, null),
    };
    if (algorithm == null || keyId == null) return const SizedBox.shrink();
    return Note(
      Icons.key_rounded,
      '${algorithm.label}, $signedWith.\nKey ${fingerprint(keyId)}'
      '${switch (envelope) {
        BatchItemEnvelope(:final index, :final count) => '\nNumber ${withCommas(index + 1)} of ${withCommas(count)}',
        _ => '',
      }}',
    );
  }
}
