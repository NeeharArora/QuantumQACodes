import 'package:material_ui/material_ui.dart';

import '../core/envelope.dart';
import '../core/envelope_codec.dart';
import '../data/vault.dart';
import 'batch_lines.dart';
import 'create_form.dart';
import 'make_codes.dart';
import 'modules.dart';
import 'words.dart';

/// Many small codes under one signature.
class CreateBatchScreen extends StatefulWidget {
  const CreateBatchScreen({super.key});

  @override
  State<CreateBatchScreen> createState() => _CreateBatchScreenState();
}

class _CreateBatchScreenState extends State<CreateBatchScreen> with CreateForm {
  final _name = TextEditingController();
  final _list = TextEditingController();
  DateTime? _lastDay;
  String? _nameError;
  String? _listError;

  @override
  void dispose() {
    _name.dispose();
    _list.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final name = _name.text.trim();
    final lines = readLines(_list.text);
    setState(() {
      _nameError = nameProblem(name);
      _listError = linesProblem(lines);
    });
    if (_nameError != null || _listError != null) return;
    final count = countOf(lines.length, 'code', 'codes');
    await make(
      'Signing $count…',
      'One of the lines is too long for a code. Please make it shorter.',
      () async {
        final signer = await mySigner();
        if (signer == null) return null;
        final now = parts.clock();
        final envelopes = await parts.work(
          batchJob(signer, name, [
            for (final line in lines)
              Claims(
                title: line.title,
                content: line.content,
                issuedAt: now,
                expiresAt: endOf(_lastDay),
              ),
          ]),
        );
        // So that this phone can check them too.
        await parts.vault.addBatch(
          decodeEnvelope(envelopes.first) as BatchSignatureEnvelope,
        );
        return MadeCode(title: name, madeAt: now, envelopes: envelopes);
      },
    );
  }

  @override
  Widget build(BuildContext context) => AppPage(
    title: 'Batch',
    intro:
        'You get one small black-and-white code for each item, and one color '
        'code for the whole batch. Whoever checks the items scans the color '
        'code once, before the first item.',
    footer: BigButton(
      label: 'Sign and make the codes',
      busy: busy,
      onPressed: _create,
    ),
    children: [
      Field(
        label: 'Name of the batch',
        hint: 'School concert',
        controller: _name,
        error: _nameError,
        onEdit: () => setState(() => _nameError = null),
        words: TextCapitalization.sentences,
      ),
      Field(
        label: 'One item on each line',
        hint: 'Seat 1, Mia Lee\nSeat 2, Ben Cole',
        controller: _list,
        error: _listError,
        onEdit: () => setState(() => _listError = null),
        lines: 5,
        words: TextCapitalization.sentences,
      ),
      ListenableBuilder(
        listenable: _list,
        builder: (_, _) => Note(
          Icons.list_rounded,
          'Title first, then a comma, then the rest. You can paste a list. '
          '${countOf(readLines(_list.text).length, 'item', 'items')} so far, '
          'up to 1,000.',
        ),
      ),
      ExpiryTile(
        day: _lastDay,
        onChanged: (day) => setState(() => _lastDay = day),
      ),
      const Note(
        Icons.confirmation_number_outlined,
        'For tickets: a copied ticket is also genuine. A phone warns when it '
        'sees the same code again, but it doesn’t know the scans of other '
        'phones. So check all tickets with one phone.',
      ),
    ],
  );
}
