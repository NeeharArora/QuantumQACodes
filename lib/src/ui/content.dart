import 'safe_text.dart';

/// What the text of a code is for.
sealed class Content {
  const Content();

  /// Everything that is not clearly something else is only text.
  factory Content.read(String text) =>
      LinkContent.read(text) ??
      WifiContent.read(text) ??
      ContactContent.read(text) ??
      const TextContent();
}

class TextContent extends Content {
  const TextContent();
}

/// An address that may be opened.
class LinkContent extends Content {
  LinkContent._(this.uri);
  final Uri uri;

  static const _schemes = {'http', 'https', 'tel', 'mailto'};

  static LinkContent? read(String text) {
    final trimmed = text.trim();
    // Phones disagree about "\" in an address, so it could lead elsewhere.
    if (hasHidden(trimmed) || trimmed.contains(RegExp(r'[\s\\]'))) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !_schemes.contains(uri.scheme)) return null;
    if (uri.scheme.startsWith('http') ? uri.host == '' : uri.path == '') {
      return null;
    }
    return LinkContent._(uri);
  }

  bool get isWeb => uri.scheme.startsWith('http');

  /// Exactly what is opened.
  String get address => uri.toString();

  /// [address] in three parts, with the host in the middle.
  (String, String, String) get parts {
    if (!isWeb) return ('${uri.scheme}:', uri.path, _after);
    final start =
        address.indexOf('://') +
        3 +
        (uri.userInfo == '' ? 0 : uri.userInfo.length + 1);
    final length = uri.host.length + (address[start] == '[' ? 2 : 0);
    return (
      address.substring(0, start),
      address.substring(start, start + length),
      address.substring(start + length),
    );
  }

  String get _after =>
      address.substring(uri.scheme.length + 1 + uri.path.length);

  /// Reasons to be careful, in plain words.
  List<String> get warnings => [
    if (uri.userInfo != '')
      'This address has extra text before the real website. Tricksters do '
          'that. The real website is ${parts.$2}.',
    if (isWeb && (uri.host.contains('xn--') || uri.host.contains('%')))
      'This website name uses special letters. They can look just like the '
          'letters of a well-known website.',
    if (uri.scheme == 'http')
      'This address is not encrypted. Others on the same network can read '
          'what you type there.',
  ];
}

/// `WIFI:T:WPA;S:name;P:password;;`
class WifiContent extends Content {
  const WifiContent({required this.name, required this.password});
  final String name;
  final String? password;

  static WifiContent? read(String text) {
    if (!text.toUpperCase().startsWith('WIFI:')) return null;
    final fields = <String, String>{};
    // A backslash stands before ; , : " and \ when they belong to the text.
    for (final m in RegExp(
      r'([A-Za-z0-9]+):((?:\\.|[^;\\])*);',
      dotAll: true,
    ).allMatches(text.substring(5))) {
      fields.putIfAbsent(
        m[1]!.toUpperCase(),
        () => m[2]!.replaceAllMapped(
          RegExp(r'\\(.)', dotAll: true),
          (c) => c[1]!,
        ),
      );
    }
    final name = fields['S'];
    if (name == null || name == '') return null;
    final password = fields['P'];
    return WifiContent(name: name, password: password == '' ? null : password);
  }

  static String _escape(String s) =>
      s.replaceAllMapped(RegExp(r'[\\;,:"]'), (m) => '\\${m[0]}');

  String get text => password == null
      ? 'WIFI:T:nopass;S:${_escape(name)};;'
      : 'WIFI:T:WPA;S:${_escape(name)};P:${_escape(password!)};;';
}

/// The common lines of a vCard.
class ContactContent extends Content {
  const ContactContent({required this.name, this.phone = '', this.email = ''});
  final String name;
  final String phone;
  final String email;

  static ContactContent? read(String text) {
    if (!text.trimLeft().toUpperCase().startsWith('BEGIN:VCARD')) return null;
    String field(String name) {
      final line = RegExp(
        '^(?:item\\d+\\.)?$name(?:;[^:\\n]*)?:(.*)\$',
        multiLine: true,
        caseSensitive: false,
      ).firstMatch(text.replaceAll('\r\n', '\n'));
      return (line?[1] ?? '')
          .replaceAllMapped(
            RegExp(r'\\(.)'),
            (m) => m[1]!.toLowerCase() == 'n' ? ' ' : m[1]!,
          )
          .trim();
    }

    final contact = ContactContent(
      name: field('FN'),
      phone: field('TEL'),
      email: field('EMAIL'),
    );
    return contact.name == '' ? null : contact;
  }

  static String _escape(String s) =>
      s.replaceAllMapped(RegExp(r'[\\;,]'), (m) => '\\${m[0]}');

  String get text => [
    'BEGIN:VCARD',
    'VERSION:3.0',
    'N:;${_escape(name)};;;',
    'FN:${_escape(name)}',
    if (phone != '') 'TEL:${_escape(phone)}',
    if (email != '') 'EMAIL:${_escape(email)}',
    'END:VCARD',
  ].join('\r\n');
}
