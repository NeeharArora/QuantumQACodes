import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:color_qr/src/core/bytes.dart';
import 'package:color_qr/src/core/envelope.dart';
import 'package:color_qr/src/core/envelope_codec.dart';
import 'package:color_qr/src/core/ml_dsa.dart';
import 'package:color_qr/src/core/signer.dart';
import 'package:color_qr/src/core/verifier.dart';
import 'package:color_qr/src/data/issuer.dart';
import 'package:flutter_test/flutter_test.dart';

/// Gives whatever it was told to, also things a careful one never would.
class TestTrust implements Trust {
  Issuer? theIssuer;
  BatchSignatureEnvelope? theBatch;

  @override
  Issuer? issuer(Uint8List keyId) => theIssuer;

  @override
  BatchSignatureEnvelope? batch(Uint8List keyId, Uint8List batchId) => theBatch;
}

Uint8List seed(int value) => Uint8List(32)..[0] = value;

Issuer issuerOf(Signer signer) => Issuer(
  algorithm: signer.algorithm,
  publicKey: signer.publicKey,
  name: 'Test',
  addedAt: DateTime.utc(2027),
);

final now = DateTime.utc(2027, 6);
final claims = Claims(
  title: 'Ticket',
  content: 'Seat 7',
  issuedAt: DateTime.utc(2027),
);

void main() {
  for (final algorithm in SignatureAlgorithm.values) {
    group(algorithm.label, () {
      final signer = Signer(algorithm: algorithm, seed: seed(1));
      final other = Signer(algorithm: algorithm, seed: seed(2));
      late TestTrust trust;
      setUp(() => trust = TestTrust()..theIssuer = issuerOf(signer));

      CheckStatus status(Envelope envelope, [DateTime? time]) =>
          check(envelope, trust: trust, now: time ?? now).status;

      test('a signed code is genuine', () {
        final envelope = signer.sign(claims);
        final result = check(envelope, trust: trust, now: now);
        expect(result.status, CheckStatus.genuine);
        expect(result.issuer, trust.theIssuer);
        expect(result.claims!.content, 'Seat 7');
        expect(result.codeHash, sha256Of(encodeEnvelope(envelope)));
      });

      test('any changed byte is never genuine', () {
        final batch = signer.signBatch('Day 1', List.filled(6, claims));
        trust.theBatch = batch.signature;
        final random = Random(3);
        for (final envelope in [signer.sign(claims), batch.items[4]]) {
          final bytes = encodeEnvelope(envelope);
          expect(status(decodeEnvelope(bytes)), CheckStatus.genuine);
          for (var i = 0; i < bytes.length; i++) {
            final changed = Uint8List.fromList(bytes);
            changed[i] ^= 1 << random.nextInt(8);
            try {
              expect(status(decodeEnvelope(changed)), CheckStatus.changed);
            } on FormatException {
              // Good.
            }
          }
        }
      });

      test('a key that is not saved proves nothing', () {
        trust.theIssuer = null;
        final batch = signer.signBatch('Day 1', [claims]);
        trust.theBatch = batch.signature;
        expect(status(signer.sign(claims)), CheckStatus.unknownIssuer);
        expect(status(batch.items.single), CheckStatus.unknownIssuer);
        expect(status(batch.signature), CheckStatus.unknownIssuer);
      });

      test('a code by another key is changed', () {
        expect(status(other.sign(claims)), CheckStatus.changed);
        // Another key that pretends to be this one.
        final forged = SignedEnvelope(
          algorithm: algorithm,
          keyId: signer.keyId,
          claims: claims,
          signature: other.sign(claims).signature,
        );
        expect(status(forged), CheckStatus.changed);
      });

      test('a signature for another purpose is not accepted', () {
        final pair = keyPairFromSeed(algorithm, seed(1));
        SignedEnvelope envelope(Uint8List signature) => SignedEnvelope(
          algorithm: algorithm,
          keyId: signer.keyId,
          claims: claims,
          signature: signature,
        );
        final message = unsignedBytes(envelope(Uint8List(0)));
        for (final purpose in SignaturePurpose.values) {
          final signature = mlDsaSign(
            algorithm,
            pair.secretKey,
            message,
            purpose,
          );
          expect(
            status(envelope(signature)),
            purpose == .signed ? CheckStatus.genuine : CheckStatus.changed,
          );
        }
      });

      test('expired only counts for genuine codes', () {
        final expiresAt = DateTime.utc(2027, 5);
        final code = signer.sign(
          Claims(
            title: '',
            content: '',
            issuedAt: DateTime.utc(2027),
            expiresAt: expiresAt,
          ),
        );
        expect(status(code), CheckStatus.expired);
        expect(status(code, expiresAt), CheckStatus.genuine);
        trust.theIssuer = null;
        expect(status(code), CheckStatus.unknownIssuer);
      });

      test('an item needs the right batch signature', () {
        final batch = signer.signBatch('Day 1', List.filled(3, claims));
        final item = batch.items[1];
        expect(status(item), CheckStatus.needsBatch);
        trust.theBatch = batch.signature;
        expect(status(item), CheckStatus.genuine);

        // A batch of the same key, but not the one of this item.
        trust.theBatch = signer
            .signBatch('Day 2', List.filled(3, claims))
            .signature;
        expect(status(item), CheckStatus.changed);

        BatchSignatureEnvelope forge({
          int? count,
          Uint8List? root,
          Uint8List? signature,
        }) => BatchSignatureEnvelope(
          algorithm: algorithm,
          keyId: signer.keyId,
          batchId: item.batchId,
          count: count ?? 3,
          root: root ?? batch.signature.root,
          name: 'Day 1',
          issuedAt: batch.signature.issuedAt,
          signature: signature ?? batch.signature.signature,
        );
        for (final forged in [
          forge(count: 4),
          forge(root: Uint8List(32)),
          forge(signature: Uint8List(algorithm.signatureBytes)),
        ]) {
          trust.theBatch = forged;
          expect(status(item), CheckStatus.changed);
          expect(status(forged), CheckStatus.changed);
        }
      });

      test('identity and batch codes', () {
        final batch = signer.signBatch('Day 1', [claims]).signature;
        expect(status(batch), CheckStatus.batchSignature);

        final identity = other.identity('Someone');
        expect(status(identity), CheckStatus.identity);
        final renamed = IdentityEnvelope(
          algorithm: algorithm,
          publicKey: identity.publicKey,
          name: 'Someone else',
          signature: identity.signature,
        );
        expect(status(renamed), CheckStatus.changed);
        expect(status(const PlainEnvelope('Hi')), CheckStatus.notSigned);
      });

      test('two signatures of the same thing differ', () {
        expect(
          signer.sign(claims).signature,
          isNot(signer.sign(claims).signature),
        );
      });

      test('1,000 items in another isolate, quickly', () async {
        final many = List.filled(1000, claims);
        final watch = Stopwatch()..start();
        final batch = await Isolate.run(() => signer.signBatch('Many', many));
        expect(watch.elapsedMilliseconds, lessThan(3000));
        trust.theBatch = batch.signature;
        for (final index in [0, 1, 500, 998, 999]) {
          expect(status(batch.items[index]), CheckStatus.genuine);
        }
        expect({for (final item in batch.items) hexOf(item.salt)}.length, 1000);

        watch.reset();
        for (var i = 0; i < 1000; i++) {
          signer.sign(claims);
        }
        printOnFailure('1,000 signatures: ${watch.elapsedMilliseconds} ms');
        expect(watch.elapsedMilliseconds, lessThan(10000));
      });
    });
  }

  test('a saved issuer with another algorithm is not accepted', () {
    final signer = Signer(algorithm: .mlDsa44, seed: seed(1));
    final strong = Signer(algorithm: .mlDsa65, seed: seed(1));
    final trust = TestTrust()..theIssuer = issuerOf(strong);
    for (final envelope in [
      signer.sign(claims),
      signer.signBatch('', [claims]).items.single,
    ]) {
      expect(
        check(envelope, trust: trust, now: now).status,
        CheckStatus.changed,
      );
    }
  });

  test('empty messages and wrong lengths are refused', () {
    final pair = keyPairFromSeed(.mlDsa44, seed(1));
    final empty = Uint8List(0);
    expect(
      () => mlDsaSign(.mlDsa44, pair.secretKey, empty, .signed),
      throwsArgumentError,
    );
    expect(
      mlDsaVerify(.mlDsa44, pair.publicKey, empty, Uint8List(2420), .signed),
      isFalse,
    );
    expect(
      () => Signer(algorithm: .mlDsa44, seed: Uint8List(31)),
      throwsArgumentError,
    );
    expect(() => keyIdOf(.mlDsa65, pair.publicKey), throwsArgumentError);
  });
}
