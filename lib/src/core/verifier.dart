import 'dart:typed_data';

import '../data/issuer.dart';
import 'bytes.dart';
import 'envelope.dart';
import 'envelope_codec.dart';
import 'merkle.dart';
import 'ml_dsa.dart';

/// The keys and batches that the person has saved.
abstract class Trust {
  Issuer? issuer(Uint8List keyId);
  BatchSignatureEnvelope? batch(Uint8List keyId, Uint8List batchId);
}

enum CheckStatus {
  /// Made by [CheckResult.issuer] and not changed since.
  genuine,

  /// Genuine, but past its date.
  expired,

  /// The signature or proof is wrong.
  changed,

  /// The key isn't saved, so nothing is proven.
  unknownIssuer,

  /// The key is saved, but the signature of the batch isn't scanned yet.
  /// Nothing is proven until then.
  needsBatch,

  /// A plain code.
  notSigned,

  /// A valid identity code. The name in it is only what its maker typed.
  identity,

  /// A valid batch signature by a saved key. It may be stored.
  batchSignature,
}

class CheckResult {
  const CheckResult({
    required this.status,
    this.issuer,
    this.claims,
    this.codeHash,
  });
  final CheckStatus status;

  /// The saved issuer that the code names. It is only proven to be the maker
  /// if [status] is genuine, expired or batchSignature.
  final Issuer? issuer;

  /// What the code says, also if that isn't proven. See [status].
  final Claims? claims;

  /// SHA-256 of the encoded envelope.
  final Uint8List? codeHash;
}

CheckResult check(
  Envelope envelope, {
  required Trust trust,
  required DateTime now,
}) {
  final issuer = switch (envelope) {
    PlainEnvelope() => null,
    SignedEnvelope(:final keyId) ||
    BatchItemEnvelope(:final keyId) ||
    BatchSignatureEnvelope(:final keyId) => trust.issuer(keyId),
    IdentityEnvelope(:final algorithm, :final publicKey) => trust.issuer(
      keyIdOf(algorithm, publicKey),
    ),
  };
  final claims = switch (envelope) {
    SignedEnvelope(:final claims) || BatchItemEnvelope(:final claims) => claims,
    _ => null,
  };
  final status = switch (envelope) {
    PlainEnvelope() => CheckStatus.notSigned,
    SignedEnvelope() => _checkSigned(envelope, issuer),
    BatchItemEnvelope() => _checkItem(envelope, issuer, trust),
    BatchSignatureEnvelope() => _checkBatch(envelope, issuer),
    IdentityEnvelope() =>
      verifyIdentity(envelope) ? CheckStatus.identity : CheckStatus.changed,
  };
  final expiresAt = claims?.expiresAt;
  final isExpired = expiresAt != null && now.isAfter(expiresAt);
  return CheckResult(
    status: status == .genuine && isExpired ? .expired : status,
    issuer: issuer,
    claims: claims,
    codeHash: sha256Of(encodeEnvelope(envelope)),
  );
}

/// Whether the maker of this identity code holds its key.
bool verifyIdentity(IdentityEnvelope envelope) => mlDsaVerify(
  envelope.algorithm,
  envelope.publicKey,
  unsignedBytes(envelope),
  envelope.signature,
  .identity,
);

CheckStatus _checkSigned(SignedEnvelope envelope, Issuer? issuer) {
  if (issuer == null) return .unknownIssuer;
  if (!_isKeyOf(issuer, envelope.algorithm, envelope.keyId)) return .changed;
  final isValid = mlDsaVerify(
    issuer.algorithm,
    issuer.publicKey,
    unsignedBytes(envelope),
    envelope.signature,
    .signed,
  );
  return isValid ? .genuine : .changed;
}

CheckStatus _checkBatch(BatchSignatureEnvelope envelope, Issuer? issuer) {
  if (issuer == null) return .unknownIssuer;
  if (!_isKeyOf(issuer, envelope.algorithm, envelope.keyId)) return .changed;
  final isValid = mlDsaVerify(
    issuer.algorithm,
    issuer.publicKey,
    unsignedBytes(envelope),
    envelope.signature,
    .batch,
  );
  return isValid ? .batchSignature : .changed;
}

CheckStatus _checkItem(BatchItemEnvelope item, Issuer? issuer, Trust trust) {
  if (issuer == null) return .unknownIssuer;
  if (!_isKeyOf(issuer, item.algorithm, item.keyId)) return .changed;
  final batch = trust.batch(item.keyId, item.batchId);
  if (batch == null) return .needsBatch;
  if (batch.algorithm != item.algorithm ||
      batch.count != item.count ||
      !sameBytes(batch.keyId, item.keyId) ||
      !sameBytes(batch.batchId, item.batchId)) {
    return .changed;
  }
  if (_checkBatch(batch, issuer) != .batchSignature) return .changed;
  final root = merkleRoot(
    leaf: merkleLeaf(unsignedBytes(item)),
    index: item.index,
    count: item.count,
    proof: item.proof,
  );
  return root != null && sameBytes(root, batch.root) ? .genuine : .changed;
}

/// The code must name exactly the saved key and algorithm.
bool _isKeyOf(Issuer issuer, SignatureAlgorithm algorithm, Uint8List keyId) =>
    issuer.algorithm == algorithm && sameBytes(issuer.keyId, keyId);
