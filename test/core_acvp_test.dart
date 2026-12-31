// These tests call the package's native functions directly: its public API
// can't sign with given randomness, and the official examples need that.
// ignore_for_file: implementation_imports, depend_on_referenced_packages
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mldsa_native/mldsa44.dart';
import 'package:mldsa_native/mldsa65.dart';
import 'package:mldsa_native/src/mldsa44_bindings.dart';
import 'package:mldsa_native/src/mldsa65_bindings.dart';
import 'package:mldsa_native/src/shared.dart';

Uint8List hex(String text) => Uint8List.fromList([
  for (var i = 0; i < text.length; i += 2)
    int.parse(text.substring(i, i + 2), radix: 16),
]);

MLDSA library(Map<String, dynamic> example) =>
    switch (example['parameterSet']) {
      'ML-DSA-44' => MLDSA44(),
      'ML-DSA-65' => MLDSA65(),
      _ => throw StateError('Unknown parameter set'),
    };

/// Signs with the given randomness instead of the system's.
Uint8List signWith(Map<String, dynamic> example, Uint8List random) => using((
  arena,
) {
  Pointer<Uint8> native(Uint8List bytes) {
    final pointer = arena<Uint8>(bytes.length + 1);
    pointer.asTypedList(bytes.length).setAll(0, bytes);
    return pointer;
  }

  final is44 = example['parameterSet'] == 'ML-DSA-44';
  final message = hex(example['message']);
  final context = hex(example['context']);
  final prefix = Uint8List.fromList([0, context.length, ...context]);
  final length = is44 ? 2420 : 3309;
  final signature = arena<Uint8>(length);
  final sign = is44 ? mldsa44_signature_internal : mldsa65_signature_internal;
  final result = sign(
    signature,
    native(message),
    message.length,
    native(prefix),
    prefix.length,
    native(random),
    native(hex(example['sk'])),
    0,
  );
  expect(result, 0);
  return Uint8List.fromList(signature.asTypedList(length));
});

void main() {
  final vectors = jsonDecode(
    File('test/vectors/mldsa_acvp.json').readAsStringSync(),
  );
  Iterable<Map<String, dynamic>> examples(String name) =>
      (vectors[name] as List).cast();
  String title(Map<String, dynamic> example) =>
      '${example['parameterSet']} ${example['tcId']}';

  for (final example in examples('keyGen')) {
    test('NIST keyGen ${title(example)}', () {
      final pair = library(example)
          .generateKeyPair(coins: hex(example['seed']));
      expect(pair.publicKey, hex(example['pk']));
      expect(pair.secretKey, hex(example['sk']));
    });
  }

  for (final example in examples('sigGen')) {
    test('NIST sigGen ${title(example)}', () {
      final random = example['rnd'] as String?;
      expect(
        signWith(example, random == null ? Uint8List(32) : hex(random)),
        hex(example['signature']),
      );
      // The function the app uses: another signature each time, all valid.
      Uint8List sign() => library(example).sign(
        hex(example['sk']),
        hex(example['message']),
        context: hex(example['context']),
      );
      final signatures = [sign(), sign()];
      expect(signatures[0], isNot(signatures[1]));
      expect(signatures[0], isNot(hex(example['signature'])));
      for (final signature in signatures) {
        expect(
          library(example).verify(
            hex(example['pk']),
            hex(example['message']),
            signature,
            context: hex(example['context']),
          ),
          isTrue,
        );
      }
    });
  }

  for (final example in examples('sigVer')) {
    test('NIST sigVer ${title(example)}: ${example['reason']}', () {
      expect(
        library(example).verify(
          hex(example['pk']),
          hex(example['message']),
          hex(example['signature']),
          context: hex(example['context']),
        ),
        example['testPassed'],
      );
    });
  }
}
