import 'dart:typed_data';

import 'bytes.dart';
import 'envelope.dart';
import 'envelope_codec.dart';
import 'merkle.dart';
import 'ml_dsa.dart';

/// Many codes under one signature. Each item stays small; the signature is a
/// code of its own.
class Batch {
  const Batch({required this.signature, required this.items});
  final BatchSignatureEnvelope signature;
  final List<BatchItemEnvelope> items;
}

/// Makes signed codes with one secret key. Holds only plain bytes, so it can be
/// sent to another isolate: `Isolate.run(() => signer.signBatch(name, claims))`.
class Signer {
  Signer._(this.algorithm, this.publicKey, this._secretKey)
    : keyId = keyIdOf(algorithm, publicKey);

  /// The same [seed] (32 random bytes) always gives the same key.
  factory Signer({
    required SignatureAlgorithm algorithm,
    required Uint8List seed,
  }) {
    final pair = keyPairFromSeed(algorithm, seed);
    return Signer._(algorithm, pair.publicKey, pair.secretKey);
  }

  final SignatureAlgorithm algorithm;
  final Uint8List publicKey;
  final Uint8List keyId;
  final Uint8List _secretKey;

  static const maxBatchItems = 100000;

  SignedEnvelope sign(Claims claims) {
    SignedEnvelope envelope(Uint8List signature) => SignedEnvelope(
      algorithm: algorithm,
      keyId: keyId,
      claims: claims,
      signature: signature,
    );
    return envelope(_signature(envelope(Uint8List(0)), .signed));
  }

  /// The code that others scan to save this key under [name].
  IdentityEnvelope identity(String name) {
    IdentityEnvelope envelope(Uint8List signature) => IdentityEnvelope(
      algorithm: algorithm,
      publicKey: publicKey,
      name: name,
      signature: signature,
    );
    return envelope(_signature(envelope(Uint8List(0)), .identity));
  }

  Batch signBatch(String name, List<Claims> claims) {
    if (claims.isEmpty || claims.length > maxBatchItems) {
      throw ArgumentError('A batch has 1 to $maxBatchItems items');
    }
    final batchId = secureRandomBytes(16);
    BatchItemEnvelope item(int index, Uint8List salt, List<Uint8List> proof) =>
        BatchItemEnvelope(
          algorithm: algorithm,
          keyId: keyId,
          batchId: batchId,
          salt: salt,
          index: index,
          count: claims.length,
          claims: claims[index],
          proof: proof,
        );
    final salts = [for (final _ in claims) secureRandomBytes(16)];
    final tree = MerkleTree([
      for (var i = 0; i < claims.length; i++)
        merkleLeaf(unsignedBytes(item(i, salts[i], const []))),
    ]);
    final issuedAt = DateTime.now().toUtc();
    BatchSignatureEnvelope envelope(Uint8List signature) =>
        BatchSignatureEnvelope(
          algorithm: algorithm,
          keyId: keyId,
          batchId: batchId,
          count: claims.length,
          root: tree.root,
          name: name,
          issuedAt: issuedAt,
          signature: signature,
        );
    return Batch(
      signature: envelope(_signature(envelope(Uint8List(0)), .batch)),
      items: [
        for (var i = 0; i < claims.length; i++)
          item(i, salts[i], tree.proof(i)),
      ],
    );
  }

  Uint8List _signature(Envelope envelope, SignaturePurpose purpose) {
    final message = unsignedBytes(envelope);
    final signature = mlDsaSign(algorithm, _secretKey, message, purpose);
    // Never hand out a code that would fail when someone scans it.
    if (!mlDsaVerify(algorithm, publicKey, message, signature, purpose)) {
      throw StateError('Signing failed');
    }
    return signature;
  }
}
