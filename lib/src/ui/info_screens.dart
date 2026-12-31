import 'package:material_ui/material_ui.dart';

import '../contact.dart';
import 'intro_screen.dart';
import 'modules.dart';
import 'words.dart';

/// How to put a maker on the list.
class HowToTrustScreen extends StatelessWidget {
  const HowToTrustScreen({super.key});

  @override
  Widget build(BuildContext context) => const AppPage(
    title: 'Add a maker',
    intro:
        'To check someone’s codes, this phone needs their public key. You add '
        'it once.',
    children: [
      TextTile(
        '1. Ask for their identity code',
        'In their app it is in the menu, under “My name and key”. Meet them, '
            'or get it from a place you trust, such as their own website.',
      ),
      TextTile('2. Scan it', 'Use the Scan tab, or choose a photo of it.'),
      TextTile(
        '3. Compare the fingerprint',
        'Both phones show the same letters and numbers if it is really their '
            'key. Then tap “trust”.',
      ),
      Note(
        Icons.info_outline_rounded,
        'Never trust an identity code only because of the name in it. Anyone '
        'can type any name.',
      ),
    ],
  );
}

class HowItWorksScreen extends StatelessWidget {
  const HowItWorksScreen({super.key});

  @override
  Widget build(BuildContext context) => AppPage(
    title: 'How it works',
    children: [
      for (final page in introPages) TextTile(page.title, page.text),
      const TextTile(
        'What “signed” means',
        'Signed codes use ML-DSA, $signedWith. Your phone makes the signature '
            'with a secret key and checks it with a public one. No quantum '
            'computer is needed, and nobody can promise that something is safe '
            'forever.',
      ),
      const TextTile(
        'What it can’t do',
        'It can’t see if a paper is the original. A photocopy of a genuine '
            'code is genuine too. And it can’t say if the text is true, only '
            'who signed it.',
      ),
      const TextTile(
        'Why color?',
        'A signature is long. A color code is three codes on top of each '
            'other, so more fits in the same space. Color codes need this app.',
      ),
      const TextTile(
        'Tickets',
        'Make a batch. Whoever checks scans the batch code once, then each '
            'ticket. The phone warns if it sees a ticket again. It only knows '
            'its own scans, so check with one phone.',
      ),
      const TextTile(
        'Your key',
        'It stays on this phone. If the phone is lost, the key is lost too. '
            'Then you make a new one, and people scan your new identity code.',
      ),
    ],
  );
}

class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) => AppPage(
    title: 'Privacy',
    intro: 'Everything stays on this phone.',
    children: [
      const TextTile(
        'No account, no ads, no tracking',
        'The app works without internet. We don’t collect anything about you.',
      ),
      const TextTile(
        'Camera and photos',
        'Pictures are read on this phone and thrown away. The app sees only '
            'the photos you choose.',
      ),
      const TextTile(
        'What is kept here',
        'Your name and key, the makers you trust, batches, the codes you made, '
            'and a mark for each genuine code you scanned, to warn about '
            'copies. “Erase everything” in the menu removes it all.',
      ),
      const TextTile(
        'When something leaves the phone',
        'Only when you share or save a picture, open a link, write to us or '
            'buy a coffee. The coffee goes through Apple.',
      ),
      if (websiteUrl != '')
        LinkTile(
          icon: Icons.privacy_tip_outlined,
          label: 'Privacy policy',
          detail: 'Opens our website',
          onTap: () => openAddress(context, '${websiteUrl}privacy.html'),
        ),
    ],
  );
}

class SupportScreen extends StatelessWidget {
  const SupportScreen({super.key});

  @override
  Widget build(BuildContext context) => AppPage(
    title: 'Support',
    children: [
      if (supportEmail != '')
        LinkTile(
          icon: Icons.mail_outline_rounded,
          label: 'Write to us',
          detail: supportEmail,
          onTap: () => openAddress(context, supportEmail),
        ),
      if (websiteUrl != '')
        LinkTile(
          icon: Icons.help_outline_rounded,
          label: 'Common questions',
          detail: 'Opens our website',
          onTap: () => openAddress(context, websiteUrl),
        ),
      const TextTile(
        'A code does not scan?',
        'Clean the camera and use more light. Hold the phone still, with the '
            'whole code in the frame. Avoid shine on the paper. Color codes '
            'must be printed in color.',
      ),
    ],
  );
}
