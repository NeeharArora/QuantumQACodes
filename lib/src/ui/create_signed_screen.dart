import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../core/envelope.dart';
import '../data/vault.dart';
import 'batch_lines.dart';
import 'create_form.dart';
import 'make_codes.dart';
import 'modules.dart';
import 'parts.dart';

/// One code with the whole signature in it.
class CreateSignedScreen extends StatefulWidget {
  const CreateSignedScreen({super.key});

  @override
  State<CreateSignedScreen> createState() => _CreateSignedScreenState();
}

class _CreateSignedScreenState extends State<CreateSignedScreen>
    with CreateForm {
  final _title = TextEditingController();
  final _content = TextEditingController();
  DateTime? _lastDay;
  var _isColor = true;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final title = _title.text.trim();
    final content = _content.text.trim();
    setState(
      () => _error = title == ''
          ? 'Please write a title.'
          : utf8.encode(title).length > maxTitleBytes
          ? 'Please use a shorter title.'
          : null,
    );
    if (_error != null) return;
    await make(
      'Signing…',
      _isColor
          ? 'This is too long for one code. Please make the text shorter.'
          : 'This is too long for a black-and-white code. Make the text '
                'shorter, or choose color.',
      () async {
        final signer = await mySigner();
        if (signer == null) return null;
        if (!_isColor && signer.algorithm == SignatureAlgorithm.mlDsa65) {
          if (!mounted) return null;
          setState(() => _isColor = true);
          say(context, _onlyColor);
          return null;
        }
        final now = parts.clock();
        final envelope = await parts.work(
          signJob(
            signer,
            Claims(
              title: title,
              content: content,
              issuedAt: now,
              expiresAt: endOf(_lastDay),
            ),
            isColor: _isColor,
          ),
        );
        return MadeCode(
          title: title,
          madeAt: now,
          envelopes: [envelope],
          isColor: _isColor,
        );
      },
    );
  }

  static const _onlyColor =
      'Your “strongest” signature is too long for black and white, so your '
      'codes are in color.';

  @override
  Widget build(BuildContext context) {
    final me = PartsScope.of(context).vault.me;
    final needsColor = me?.algorithm == SignatureAlgorithm.mlDsa65;
    return AppPage(
      title: 'Signed code',
      intro: 'Others can check that you made it and that nobody changed it.',
      footer: BigButton(
        label: 'Sign and make the code',
        busy: busy,
        onPressed: _create,
      ),
      children: [
        Field(
          label: 'Title',
          hint: 'Swimming certificate',
          controller: _title,
          error: _error,
          onEdit: () => setState(() => _error = null),
          words: TextCapitalization.sentences,
        ),
        Field(
          label: 'What it says',
          hint: 'Mia Lee swam 100 meters.',
          controller: _content,
          lines: 3,
          words: TextCapitalization.sentences,
        ),
        ExpiryTile(
          day: _lastDay,
          onChanged: (day) => setState(() => _lastDay = day),
        ),
        Tile(
          title: 'Look',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!needsColor) ...[
                Pills(
                  options: const {true: 'Color', false: 'Black and white'},
                  chosen: _isColor,
                  onChosen: (value) => setState(() => _isColor = value),
                ),
                const SizedBox(height: 14),
              ],
              Text(
                needsColor
                    ? _onlyColor
                    : _isColor
                    ? 'Holds more and has larger dots. Print it in color. '
                          'Only this app can read it.'
                    : 'For printers without color. It holds less text and has '
                          'very fine dots. Only this app can check it.',
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
