import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../data/issuer.dart';
import '../data/vault.dart';
import 'code_card.dart';
import 'make_codes.dart';
import 'maker_screen.dart';
import 'modules.dart';
import 'parts.dart';
import 'safe_text.dart';
import 'trust_tiles.dart';
import 'words.dart';

/// My name and key, so that others can trust my codes.
class IdentityScreen extends StatelessWidget {
  const IdentityScreen({super.key});

  Future<void> _rename(BuildContext context, Issuer me) async {
    final vault = PartsScope.read(context).vault;
    final name = await askName(
      context,
      title: 'Your name',
      text:
          'People who already trust you keep seeing the old name until they '
          'scan your identity code again.',
      yes: 'Save',
      name: me.name,
      check: nameProblem,
    );
    if (name != null) await vault.renameMe(name);
  }

  @override
  Widget build(BuildContext context) {
    final me = PartsScope.of(context).vault.me;
    if (me == null) {
      return AppPage(
        title: 'My name and key',
        intro:
            'You need a key only to sign codes yourself. Checking codes works '
            'without one.',
        children: [
          BigButton(
            label: 'Make my key',
            icon: Icons.key_rounded,
            onPressed: () => openScreen<bool>(context, const MakerScreen()),
          ),
        ],
      );
    }
    return AppPage(
      title: safeLine(me.name),
      intro:
          'This is your identity code. Let others scan it once, then their '
          'phone can check everything you sign.',
      children: [
        // A new name or key needs a new picture.
        _MyCode(key: ValueKey((me.name, fingerprint(me.keyId))), me: me),
        FingerprintTile(
          keyId: me.keyId,
          text:
              'Read it to the person who scans your code. If it is the same on '
              'their phone, they have your real key.',
        ),
        LinkTile(
          icon: Icons.edit_rounded,
          label: 'Change my name',
          onTap: () => _rename(context, me),
        ),
        Note(
          Icons.key_rounded,
          '${me.algorithm.label}, $signedWith. The secret key stays on this '
          'phone and is lost with it.',
        ),
      ],
    );
  }
}

class _MyCode extends StatefulWidget {
  const _MyCode({super.key, required this.me});
  final Issuer me;

  @override
  State<_MyCode> createState() => _MyCodeState();
}

class _MyCodeState extends State<_MyCode> {
  late final AppParts _parts = PartsScope.read(context);
  Uint8List? _envelope;
  var _isLost = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final signer = await _parts.vault.signer();
      final envelope = await _parts.work(identityJob(signer, widget.me.name));
      if (mounted) setState(() => _envelope = envelope);
    } on KeyLostException {
      if (mounted) setState(() => _isLost = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLost) {
      return Tile(
        title: 'Your key is not on this phone',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'That happens after moving to a new phone. Make a new key to '
              'sign again.',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 14),
            BigButton(
              label: 'Make a new key',
              onPressed: () =>
                  openScreen<bool>(context, const MakerScreen(isLost: true)),
            ),
          ],
        ),
      );
    }
    return switch (_envelope) {
      null => const CodePicture(grid: null, label: 'Your identity code'),
      final envelope => CodeCard(
        name: '${safeLine(widget.me.name)} identity code',
        source: CodeSource.envelope(envelope, isColor: true),
      ),
    };
  }
}
