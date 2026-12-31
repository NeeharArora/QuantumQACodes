import 'package:material_ui/material_ui.dart';

import '../core/envelope.dart';
import '../core/verifier.dart';
import 'theme.dart';

/// A verdict in big plain words.
typedef Verdict = ({Color color, IconData icon, String title, String text});

/// [issuer] is the name on the list on this phone, if there is one.
Verdict verdictFor(CheckStatus status, String? issuer) => switch (status) {
  CheckStatus.genuine => (
    color: goodColor,
    icon: Icons.verified_rounded,
    title: 'Genuine',
    text: 'Made by $issuer. Nobody has changed it.',
  ),
  CheckStatus.expired => (
    color: careColor,
    icon: Icons.event_busy_rounded,
    title: 'Expired',
    text: 'Made by $issuer, but its time is over. It is no longer valid.',
  ),
  CheckStatus.changed => (
    color: badColor,
    icon: Icons.gpp_bad_rounded,
    title: 'Changed or fake',
    text: issuer == null
        ? 'The signature is wrong. Don’t trust this code.'
        : 'It says it is from $issuer, but the signature is wrong. Don’t '
              'trust this code.',
  ),
  CheckStatus.unknownIssuer => (
    color: plainColor,
    icon: Icons.help_rounded,
    title: 'Unknown issuer',
    text: 'The maker of this code is not on your list. Nothing is proven.',
  ),
  CheckStatus.needsBatch => (
    color: accent,
    icon: Icons.layers_rounded,
    title: 'Scan the batch code first',
    text:
        'This code belongs to a batch. Scan the one big color code of the '
        'batch, then scan this one again. Nothing is proven yet.',
  ),
  CheckStatus.notSigned => (
    color: plainColor,
    icon: Icons.qr_code_2_rounded,
    title: 'Not signed',
    text:
        'An ordinary code. Anyone can make one, so nobody knows who it is '
        'from.',
  ),
  CheckStatus.identity => (
    color: accent,
    icon: Icons.badge_rounded,
    title: 'Identity code',
    text:
        'With it you can check the codes this person makes. First make sure '
        'that it is really theirs.',
  ),
  CheckStatus.batchSignature => (
    color: goodColor,
    icon: Icons.layers_rounded,
    title: 'Batch code',
    text: 'Made by $issuer. Save it to check the codes of this batch.',
  ),
};

const unreadable = (
  color: plainColor,
  icon: Icons.broken_image_rounded,
  title: 'Can’t read this code',
  text:
      'It is damaged, or it was made by a newer version of this app. Nothing '
      'is proven.',
);

/// What a signed code says, whether it is true or not.
Claims? claimsOf(Envelope envelope) => switch (envelope) {
  SignedEnvelope(:final claims) || BatchItemEnvelope(:final claims) => claims,
  _ => null,
};
