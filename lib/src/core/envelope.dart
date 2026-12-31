import 'dart:typed_data';

/// The signature algorithms the app knows. [id] is written in every code, so
/// that a weakened algorithm can be replaced later. See docs/format.md.
enum SignatureAlgorithm {
  mlDsa44(1, 'ML-DSA-44', publicKeyBytes: 1312, signatureBytes: 2420),
  mlDsa65(2, 'ML-DSA-65', publicKeyBytes: 1952, signatureBytes: 3309);

  const SignatureAlgorithm(
    this.id,
    this.label, {
    required this.publicKeyBytes,
    required this.signatureBytes,
  });
  final int id;
  final String label;
  final int publicKeyBytes;
  final int signatureBytes;
}

/// What the maker of a code says in it.
class Claims {
  const Claims({
    required this.title,
    required this.content,
    required this.issuedAt,
    this.expiresAt,
  });
  final String title;
  final String content;
  final DateTime issuedAt;
  final DateTime? expiresAt;
}

/// The content of one code. [Envelope.decode] never trusts its input.
sealed class Envelope {
  const Envelope();
}

class PlainEnvelope extends Envelope {
  const PlainEnvelope(this.content);
  final String content;
}

class SignedEnvelope extends Envelope {
  const SignedEnvelope({
    required this.algorithm,
    required this.keyId,
    required this.claims,
    required this.signature,
  });
  final SignatureAlgorithm algorithm;
  final Uint8List keyId;
  final Claims claims;
  final Uint8List signature;
}

class BatchItemEnvelope extends Envelope {
  const BatchItemEnvelope({
    required this.algorithm,
    required this.keyId,
    required this.batchId,
    required this.salt,
    required this.index,
    required this.count,
    required this.claims,
    required this.proof,
  });
  final SignatureAlgorithm algorithm;
  final Uint8List keyId;
  final Uint8List batchId;
  final Uint8List salt;
  final int index;
  final int count;
  final Claims claims;
  final List<Uint8List> proof;
}

class BatchSignatureEnvelope extends Envelope {
  const BatchSignatureEnvelope({
    required this.algorithm,
    required this.keyId,
    required this.batchId,
    required this.count,
    required this.root,
    required this.name,
    required this.issuedAt,
    required this.signature,
  });
  final SignatureAlgorithm algorithm;
  final Uint8List keyId;
  final Uint8List batchId;
  final int count;
  final Uint8List root;
  final String name;
  final DateTime issuedAt;
  final Uint8List signature;
}

class IdentityEnvelope extends Envelope {
  const IdentityEnvelope({
    required this.algorithm,
    required this.publicKey,
    required this.name,
    required this.signature,
  });
  final SignatureAlgorithm algorithm;
  final Uint8List publicKey;
  final String name;
  final Uint8List signature;
}
