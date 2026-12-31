import 'dart:typed_data';

const _alphabet = r'0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ $%*+-./:';

/// Base45 (RFC 9285): bytes as text that fits an alphanumeric QR code.
String base45Encode(Uint8List bytes) {
  final text = StringBuffer();
  for (var i = 0; i < bytes.length; i += 2) {
    final isPair = i + 1 < bytes.length;
    var value = isPair ? bytes[i] << 8 | bytes[i + 1] : bytes[i];
    for (var digit = 0; digit < (isPair ? 3 : 2); digit++) {
      text.write(_alphabet[value % 45]);
      value ~/= 45;
    }
  }
  return text.toString();
}

/// Throws [FormatException] if [text] isn't exact Base45.
Uint8List base45Decode(String text) {
  if (text.length % 3 == 1) throw const FormatException('Wrong Base45 length');
  final bytes = BytesBuilder(copy: false);
  for (var i = 0; i < text.length; i += 3) {
    final isPair = i + 2 < text.length;
    var value = _digit(text, i) + _digit(text, i + 1) * 45;
    if (isPair) value += _digit(text, i + 2) * 45 * 45;
    if (value > (isPair ? 0xffff : 0xff)) {
      throw const FormatException('Wrong Base45 value');
    }
    if (isPair) bytes.addByte(value >> 8);
    bytes.addByte(value & 0xff);
  }
  return bytes.takeBytes();
}

int _digit(String text, int at) {
  final digit = _alphabet.indexOf(text[at]);
  if (digit < 0) throw const FormatException('Wrong Base45 character');
  return digit;
}
