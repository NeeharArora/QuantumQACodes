import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

bool sameBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

String hexOf(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

Uint8List sha256Of(List<int> bytes) =>
    Uint8List.fromList(sha256.convert(bytes).bytes);

/// Random bytes from the operating system, good enough for keys.
Uint8List secureRandomBytes(int length) {
  final random = Random.secure();
  final bytes = Uint8List(length);
  for (var i = 0; i < length; i++) {
    bytes[i] = random.nextInt(256);
  }
  return bytes;
}
