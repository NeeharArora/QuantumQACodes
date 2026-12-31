import 'dart:convert';
import 'dart:typed_data';

import 'package:mldsa_native/mldsa44.dart';
import 'package:mldsa_native/mldsa65.dart';

import 'bytes.dart';
import 'envelope.dart';

/// What a signature is for. A signature made for one purpose is never valid
/// for another.
enum SignaturePurpose {
  signed('ColorQR/1/signed'),
  batch('ColorQR/1/batch'),
  identity('ColorQR/1/identity');

  const SignaturePurpose(this.context);
  final String context;
}

const seedBytes = 32;

/// The name of a key: the first 16 bytes of SHA-256(algorithm, public key).
Uint8List keyIdOf(SignatureAlgorithm algorithm, Uint8List publicKey) {
  if (publicKey.length != algorithm.publicKeyBytes) {
    throw ArgumentError('Wrong public key length');
  }
  return Uint8List.sublistView(sha256Of([algorithm.id, ...publicKey]), 0, 16);
}

({Uint8List publicKey, Uint8List secretKey}) keyPairFromSeed(
  SignatureAlgorithm algorithm,
  Uint8List seed,
) {
  if (seed.length != seedBytes) throw ArgumentError('Wrong seed length');
  final pair = switch (algorithm) {
    .mlDsa44 => MLDSA44().generateKeyPair(coins: seed),
    .mlDsa65 => MLDSA65().generateKeyPair(coins: seed),
  };
  return (publicKey: pair.publicKey, secretKey: pair.secretKey);
}

/// Signs [message]. The library mixes in fresh randomness from the operating
/// system each time ("hedged" signing), so two signatures differ.
Uint8List mlDsaSign(
  SignatureAlgorithm algorithm,
  Uint8List secretKey,
  Uint8List message,
  SignaturePurpose purpose,
) {
  if (message.isEmpty) throw ArgumentError('Nothing to sign');
  final context = utf8.encode(purpose.context);
  return switch (algorithm) {
    .mlDsa44 => MLDSA44().sign(secretKey, message, context: context),
    .mlDsa65 => MLDSA65().sign(secretKey, message, context: context),
  };
}

bool mlDsaVerify(
  SignatureAlgorithm algorithm,
  Uint8List publicKey,
  Uint8List message,
  Uint8List signature,
  SignaturePurpose purpose,
) {
  if (message.isEmpty) return false;
  final context = utf8.encode(purpose.context);
  return switch (algorithm) {
    .mlDsa44 => MLDSA44().verify(
      publicKey,
      message,
      signature,
      context: context,
    ),
    .mlDsa65 => MLDSA65().verify(
      publicKey,
      message,
      signature,
      context: context,
    ),
  };
}
