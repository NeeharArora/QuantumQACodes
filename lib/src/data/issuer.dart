import 'dart:typed_data';

import '../core/bytes.dart';
import '../core/envelope.dart';
import '../core/ml_dsa.dart';

/// Someone whose codes the app can check. Two issuers are the same if they
/// have the same key, whatever their names are.
class Issuer {
  Issuer({
    required this.algorithm,
    required this.publicKey,
    required this.name,
    required this.addedAt,
    this.isMe = false,
  }) : keyId = keyIdOf(algorithm, publicKey);

  final SignatureAlgorithm algorithm;
  final Uint8List publicKey;

  /// Always calculated from the key, so the two can't disagree.
  final Uint8List keyId;
  final String name;
  final DateTime addedAt;
  final bool isMe;

  @override
  bool operator ==(Object other) =>
      other is Issuer && sameBytes(keyId, other.keyId);

  @override
  int get hashCode => Object.hashAll(keyId);
}
