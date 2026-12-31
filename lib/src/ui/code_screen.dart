import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../core/envelope.dart';
import '../core/envelope_codec.dart';
import '../data/vault.dart';
import 'code_card.dart';
import 'make_codes.dart';
import 'modules.dart';
import 'parts.dart';
import 'pictures.dart';
import 'safe_text.dart';
import 'words.dart';

bool isBatch(MadeCode made) => made.envelopes.length > 1;

/// "Signed, color", to tell the codes in a list apart.
String kindOf(MadeCode made) => isBatch(made)
    ? 'Batch of ${countOf(made.envelopes.length - 1, 'code', 'codes')}'
    : made.plainText != null
    ? 'Ordinary code'
    : made.isColor
    ? 'Signed, color'
    : 'Signed, black and white';

/// A code that was made on this phone.
class CodeScreen extends StatelessWidget {
  const CodeScreen({super.key, required this.made});
  final MadeCode made;

  Future<void> _delete(BuildContext context) async {
    final vault = PartsScope.read(context).vault;
    final isSure = await confirm(
      context,
      title: 'Delete this code?',
      text:
          'It disappears from this phone. Pictures you saved or printed keep '
          'working.',
      yes: 'Delete',
      isRisky: true,
    );
    if (!isSure) return;
    await vault.removeMade(made);
    if (context.mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final title = safeLine(made.title);
    final isMany = isBatch(made);
    final isColor = made.isColor || isMany;
    return AppPage(
      title: title,
      intro: '${kindOf(made)}, made on ${dayOf(context, made.madeAt)}',
      rowCount: isMany ? made.envelopes.length - 1 : 0,
      rows: (context, i) =>
          _ItemTile(number: i + 1, envelope: made.envelopes[i + 1]),
      children: [
        if (isMany)
          const TextTile(
            'The batch code',
            'Everyone who checks the items scans this color code once. The '
                'small codes for the items are below.',
          ),
        CodeCard(
          name: isMany ? '$title batch code' : title,
          source: made.plainText != null
              ? CodeSource.text(made.plainText!)
              : CodeSource.envelope(made.envelopes.first, isColor: isColor),
        ),
        if (made.plainText != null)
          const Note(
            Icons.smartphone_rounded,
            'Any phone can read this code. It is not signed.',
          )
        else ...[
          Note(
            Icons.phone_iphone_rounded,
            isColor
                ? 'Color codes need this app. Other scanners can’t read them. '
                      'Print in color, at least 6 cm (2.5 in) wide.'
                : 'Only this app can check the signature.',
          ),
          const Note(
            Icons.copy_rounded,
            'A photocopy of a genuine code also checks as genuine.',
          ),
          const Note(
            Icons.badge_outlined,
            'Others must first scan your identity code. It is in the menu, '
            'under “My name and key”.',
          ),
        ],
        if (isMany) _ShareAll(made: made),
        Center(
          child: TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            icon: const Icon(Icons.delete_outline_rounded),
            label: const Text('Delete'),
            onPressed: () => _delete(context),
          ),
        ),
      ],
    );
  }
}

String _titleOf(Uint8List envelope) => switch (decodeEnvelope(envelope)) {
  BatchItemEnvelope(:final claims) => safeLine(claims.title),
  _ => '',
};

class _ItemTile extends StatelessWidget {
  const _ItemTile({required this.number, required this.envelope});
  final int number;
  final Uint8List envelope;

  @override
  Widget build(BuildContext context) {
    final title = _titleOf(envelope);
    return LinkTile(
      icon: Icons.qr_code_2_rounded,
      label: title,
      detail: 'Number ${withCommas(number)}',
      onTap: () => openScreen<void>(
        context,
        AppPage(
          title: title,
          intro: 'Number ${withCommas(number)}',
          children: [
            CodeCard(
              name: title,
              source: CodeSource.envelope(envelope, isColor: false),
            ),
          ],
        ),
      ),
    );
  }
}

/// The person left the screen, so the rest of the pictures isn't needed.
class _Stopped implements Exception {}

/// Shares every picture of a batch at once.
class _ShareAll extends StatefulWidget {
  const _ShareAll({required this.made});
  final MadeCode made;

  @override
  State<_ShareAll> createState() => _ShareAllState();
}

class _ShareAllState extends State<_ShareAll> {
  int? _done;

  int get _count => widget.made.envelopes.length;

  Future<void> _share() async {
    final parts = PartsScope.read(context);
    final origin = originOf(context);
    final envelopes = widget.made.envelopes;
    final digits = '$_count'.length;
    setState(() => _done = 0);
    try {
      await parts.pictures.share(
        [
          'batch-code-${fileName(widget.made.title)}',
          for (var i = 1; i < _count; i++)
            '${'$i'.padLeft(digits, '0')}-${fileName(_titleOf(envelopes[i]))}',
        ],
        (i) async {
          if (!mounted) throw _Stopped();
          final png = await parts.work(
            pictureJob(
              CodeSource.envelope(envelopes[i], isColor: i == 0),
              i == 0 ? 1600 : 800,
            ),
          );
          if (mounted) setState(() => _done = i + 1);
          return png;
        },
        origin,
      );
    } on _Stopped {
      return;
    } on Exception {
      if (mounted) say(context, 'That did not work. Please try again.');
    }
    if (mounted) setState(() => _done = null);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      BigButton(
        label: 'Share all ${withCommas(_count)} pictures',
        icon: Icons.collections_outlined,
        onPressed: _share,
        busy: switch (_done) {
          null => null,
          final done when done < _count =>
            'Picture ${withCommas(done + 1)} of ${withCommas(_count)}',
          _ => 'One moment…',
        },
      ),
      if (_done case final done?)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: LinearProgressIndicator(
            value: done / _count,
            minHeight: 8,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
    ],
  );
}
