/// Text from a code is written by a stranger. These characters are invisible or
/// turn the reading direction around, so that a text looks like another one.
/// The joiners U+200C and U+200D stay, because emoji and many scripts need them.
final _hidden = RegExp(
  '[\u0000-\u0008\u000B-\u001F\u007F-\u009F\u00AD\u061C\u115F\u1160\u180E'
  '\u200B\u200E\u200F\u2028-\u202E\u2060-\u206F\u3164\uFEFF\uFFA0'
  '\\uFFF9-\\uFFFB\\u{E0000}-\\u{E007F}]',
  unicode: true,
);

/// [text] with a visible mark in place of every hidden character.
String safeText(String text) =>
    text.replaceAll('\r\n', '\n').replaceAll(_hidden, '\uFFFD');

/// The same on one line, for titles and names.
String safeLine(String text) =>
    safeText(text).replaceAll(RegExp(r'\s+'), ' ').trim();

bool hasHidden(String text) => _hidden.hasMatch(text.replaceAll('\r\n', '\n'));
