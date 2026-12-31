import 'package:material_ui/material_ui.dart';

import '../data/vault.dart';
import 'content.dart';
import 'create_form.dart';
import 'make_codes.dart';
import 'modules.dart';

enum _Kind { link, text, wifi, contact }

/// An ordinary QR code that any phone reads.
class CreatePlainScreen extends StatefulWidget {
  const CreatePlainScreen({super.key});

  @override
  State<CreatePlainScreen> createState() => _CreatePlainScreenState();
}

class _CreatePlainScreenState extends State<CreatePlainScreen> with CreateForm {
  var _kind = _Kind.link;
  var _hasPassword = true;
  String? _error;

  final _link = TextEditingController();
  final _text = TextEditingController();
  final _network = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();

  @override
  void dispose() {
    for (final c in [
      _link,
      _text,
      _network,
      _password,
      _name,
      _phone,
      _email,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// The title and the text of the code, or what is wrong.
  ({String title, String text, String? problem}) _read() {
    ({String title, String text, String? problem}) wrong(String problem) =>
        (title: '', text: '', problem: problem);
    switch (_kind) {
      case _Kind.link:
        final typed = _link.text.trim();
        if (typed == '') return wrong('Please write an address.');
        final link =
            LinkContent.read(typed) ??
            (typed.contains('://') ? null : LinkContent.read('https://$typed'));
        if (link == null || (link.isWeb && !link.uri.host.contains('.'))) {
          return wrong(
            'This is not a web address. It should look like example.com.',
          );
        }
        final title = link.isWeb ? link.uri.host : link.uri.path;
        return (title: title, text: link.address, problem: null);
      case _Kind.text:
        final text = _text.text.trim();
        if (text == '') return wrong('Please write something.');
        return (title: text.split('\n').first, text: text, problem: null);
      case _Kind.wifi:
        final name = _network.text;
        if (name.trim() == '') return wrong('Please write the network name.');
        final password = _hasPassword ? _password.text : null;
        if (password != null && password.length < 8) {
          return wrong('A Wi-Fi password has at least 8 characters.');
        }
        final wifi = WifiContent(name: name, password: password);
        return (title: 'Wi-Fi $name', text: wifi.text, problem: null);
      case _Kind.contact:
        final name = _name.text.trim();
        if (name == '') return wrong('Please write a name.');
        final contact = ContactContent(
          name: name,
          phone: _phone.text.trim(),
          email: _email.text.trim(),
        );
        return (title: name, text: contact.text, problem: null);
    }
  }

  Future<void> _create() async {
    final (:title, :text, :problem) = _read();
    setState(() => _error = problem);
    if (problem != null) return;
    await make(
      'Making the code…',
      'This is too long for one code. Please make it shorter.',
      () async {
        await parts.work(gridJob(CodeSource.text(text)));
        return MadeCode(title: title, madeAt: parts.clock(), plainText: text);
      },
    );
  }

  @override
  Widget build(BuildContext context) => AppPage(
    title: 'Ordinary code',
    intro: 'Any phone can read it. It is not signed.',
    footer: BigButton(label: 'Make the code', busy: busy, onPressed: _create),
    children: [
      Pills(
        options: const {
          _Kind.link: 'Link',
          _Kind.text: 'Text',
          _Kind.wifi: 'Wi-Fi',
          _Kind.contact: 'Contact',
        },
        chosen: _kind,
        onChosen: (kind) => setState(() {
          _kind = kind;
          _error = null;
        }),
      ),
      ...switch (_kind) {
        _Kind.link => [
          Field(
            label: 'Web address',
            hint: 'example.com',
            controller: _link,
            error: _error,
            onEdit: () => setState(() => _error = null),
            keyboard: TextInputType.url,
            isExact: true,
          ),
        ],
        _Kind.text => [
          Field(
            label: 'Text',
            controller: _text,
            error: _error,
            onEdit: () => setState(() => _error = null),
            lines: 4,
            words: TextCapitalization.sentences,
          ),
        ],
        _Kind.wifi => [
          Field(
            label: 'Network name',
            controller: _network,
            error: _error,
            onEdit: () => setState(() => _error = null),
            isExact: true,
          ),
          Pills(
            options: const {true: 'With password', false: 'No password'},
            chosen: _hasPassword,
            onChosen: (has) => setState(() => _hasPassword = has),
          ),
          if (_hasPassword)
            Field(label: 'Password', controller: _password, isExact: true),
          const Note(
            Icons.visibility_rounded,
            'Everyone who scans this code can read the password.',
          ),
        ],
        _Kind.contact => [
          Field(
            label: 'Name',
            controller: _name,
            error: _error,
            onEdit: () => setState(() => _error = null),
            words: TextCapitalization.words,
          ),
          Field(
            label: 'Phone, if you like',
            controller: _phone,
            keyboard: TextInputType.phone,
            isExact: true,
          ),
          Field(
            label: 'Email, if you like',
            controller: _email,
            keyboard: TextInputType.emailAddress,
            isExact: true,
          ),
        ],
      },
    ],
  );
}
