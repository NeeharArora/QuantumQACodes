import 'package:material_ui/material_ui.dart';

import '../core/envelope.dart';
import 'create_form.dart';
import 'modules.dart';
import 'parts.dart';
import 'words.dart';

/// Makes the key of this phone. Gives back true when it is made.
class MakerScreen extends StatefulWidget {
  const MakerScreen({super.key, this.isLost = false});

  /// The old key is not on this phone any more.
  final bool isLost;

  @override
  State<MakerScreen> createState() => _MakerScreenState();
}

class _MakerScreenState extends State<MakerScreen> {
  final _name = TextEditingController();
  var _algorithm = SignatureAlgorithm.mlDsa44;
  String? _error;
  String? _busy;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final name = _name.text.trim();
    setState(() => _error = nameProblem(name));
    if (_error != null) return;
    setState(() => _busy = 'Making your key…');
    try {
      await PartsScope.read(context).vault.createMe(name, _algorithm);
      if (mounted) Navigator.pop(context, true);
    } on Exception {
      if (!mounted) return;
      setState(() => _busy = null);
      say(context, 'The key could not be saved. Please try again.');
    }
  }

  @override
  Widget build(BuildContext context) => AppPage(
    title: widget.isLost ? 'A new key' : 'Your name and key',
    intro: widget.isLost
        ? 'Your old key is not on this phone any more. Make a new one, and '
              'show your new identity code to the people who check your codes.'
        : 'To sign, you need a key. You make it once. The key is a secret '
              'that only this phone knows.',
    footer: BigButton(label: 'Make my key', busy: _busy, onPressed: _create),
    children: [
      Field(
        label: 'Your name, or the name of your group',
        hint: 'Green Hill School',
        controller: _name,
        error: _error,
        onEdit: () => setState(() => _error = null),
        words: TextCapitalization.words,
      ),
      Tile(
        title: 'Strength',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Pills(
              options: const {
                SignatureAlgorithm.mlDsa44: 'Standard',
                SignatureAlgorithm.mlDsa65: 'Strongest',
              },
              chosen: _algorithm,
              onChosen: (value) => setState(() => _algorithm = value),
            ),
            const SizedBox(height: 14),
            Text(
              _algorithm == SignatureAlgorithm.mlDsa44
                  ? 'Good for almost everything. Codes are easier to scan.'
                  : 'Larger codes with finer dots, only in color.',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 6),
            Text(
              'Signed with ${_algorithm.label}, $signedWith.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
      const TextTile(
        'It stays on this phone',
        'Your key is never sent anywhere, and nobody can get it back for you. '
            'If this phone is lost, the key is lost with it. Codes you already '
            'made still check as genuine.',
      ),
    ],
  );
}
