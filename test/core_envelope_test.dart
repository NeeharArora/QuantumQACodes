import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:color_qr/src/core/base45.dart';
import 'package:color_qr/src/core/bytes.dart';
import 'package:color_qr/src/core/envelope.dart';
import 'package:color_qr/src/core/envelope_codec.dart';
import 'package:color_qr/src/core/merkle.dart';
import 'package:color_qr/src/core/signer.dart';
import 'package:flutter_test/flutter_test.dart';

final time = DateTime.utc(2027, 1, 2, 3, 4, 5);

Claims claims(String title, {DateTime? expiresAt}) => Claims(
  title: title,
  content: 'https://example.com/$title',
  issuedAt: time,
  expiresAt: expiresAt,
);

void main() {
  final signer = Signer(
    algorithm: .mlDsa44,
    seed: Uint8List.fromList(List.generate(32, (i) => i)),
  );
  final signer65 = Signer(algorithm: .mlDsa65, seed: Uint8List(32));
  final batch = signer.signBatch('Tickets', [
    for (var i = 0; i < 5; i++) claims('Seat $i'),
  ]);
  final samples = <Envelope>[
    const PlainEnvelope(''),
    const PlainEnvelope('नमस्ते, hello'),
    signer.sign(claims('One', expiresAt: DateTime.utc(2106))),
    signer65.sign(claims('Two')),
    signer65.identity('Neehar'),
    batch.signature,
    ...batch.items,
  ];

  test('every kind survives encoding and decoding', () {
    for (final sample in samples) {
      final bytes = encodeEnvelope(sample);
      final decoded = decodeEnvelope(bytes);
      expect(decoded.runtimeType, sample.runtimeType);
      expect(encodeEnvelope(decoded), bytes);
      expect(envelopeFromText(envelopeToText(bytes)), bytes);
    }
    final decoded = decodeEnvelope(encodeEnvelope(samples[2]));
    decoded as SignedEnvelope;
    expect(decoded.claims.title, 'One');
    expect(decoded.claims.issuedAt, time);
    expect(decoded.claims.expiresAt, DateTime.utc(2106));
  });

  test('the bytes are as in docs/format.md', () {
    expect(encodeEnvelope(const PlainEnvelope('Hi')), [
      ...[0x43, 0x51, 1, 0, 0, 2],
      ...utf8.encode('Hi'),
    ]);
    final signed = encodeEnvelope(signer.sign(claims('A')));
    expect(signed.sublist(0, 5), [0x43, 0x51, 1, 1, 1]);
    expect(signed.sublist(5, 21), signer.keyId);
    expect(signer.keyId, sha256Of([1, ...signer.publicKey]).sublist(0, 16));
    expect(signed.sublist(21, 23), [1, 0x41]);
  });

  test('a byte order mark at the start of a text is kept', () {
    final bytes = encodeEnvelope(const PlainEnvelope('\ufeffHi'));
    final decoded = decodeEnvelope(bytes) as PlainEnvelope;
    expect(decoded.content, '\ufeffHi');
  });

  test('too long or impossible fields are refused when encoding', () {
    for (final bad in [
      claims('x' * 256),
      Claims(title: '', content: 'x' * 65536, issuedAt: time),
      Claims(title: '', content: '', issuedAt: DateTime.utc(1969)),
      Claims(title: '', content: '', issuedAt: DateTime.utc(2107)),
      claims('', expiresAt: DateTime.utc(1970)),
    ]) {
      expect(() => signer.sign(bad), throwsArgumentError);
    }
    expect(() => signer.identity('é' * 128), throwsArgumentError);
    expect(() => signer.signBatch('', []), throwsArgumentError);
  });

  test('damaged envelopes are refused', () {
    void refuse(List<int> bytes) => expect(
      () => decodeEnvelope(Uint8List.fromList(bytes)),
      throwsFormatException,
    );
    for (final sample in samples) {
      final bytes = encodeEnvelope(sample);
      refuse([...bytes, 0]);
      for (var length = 0; length < bytes.length; length++) {
        refuse(bytes.sublist(0, length));
      }
      refuse([0x44, ...bytes.skip(1)]);
      refuse([0x43, 0x51, 2, ...bytes.skip(3)]);
      refuse([0x43, 0x51, 1, 5, ...bytes.skip(4)]);
    }
    refuse([0x43, 0x51, 1, 0, 0, 1, 0xff]);
    refuse(Uint8List(1000000));
    for (final algorithm in [0, 3, 255]) {
      final bytes = encodeEnvelope(samples[2]);
      bytes[4] = algorithm;
      refuse(bytes);
    }

    // Item: index at 53, count at 57.
    final item = encodeEnvelope(batch.items[2]);
    refuse([...item]..[56] = 5);
    refuse([...item]..[56] = 255);
    refuse([...item]..[56] = 4);
    refuse([...item]..[60] = 0);
    refuse([...item]..[57] = 255);
    // Batch signature: count at 37.
    refuse(encodeEnvelope(batch.signature)..[40] = 0);
  });

  test('random changes give a FormatException or a valid envelope', () {
    final random = Random(1);
    final encoded = [for (final sample in samples) encodeEnvelope(sample)];
    for (var round = 0; round < 20000; round++) {
      var bytes = Uint8List.fromList(encoded[random.nextInt(encoded.length)]);
      for (var i = random.nextInt(4); i >= 0; i--) {
        // Mostly in the first part, where the lengths are.
        final end = random.nextBool() ? min(120, bytes.length) : bytes.length;
        bytes[random.nextInt(end)] = random.nextInt(256);
      }
      if (random.nextInt(4) == 0) {
        bytes = bytes.sublist(0, random.nextInt(bytes.length) + 1);
      }
      try {
        expect(encodeEnvelope(decodeEnvelope(bytes)), bytes);
      } on FormatException {
        // Good.
      }
    }
    for (var round = 0; round < 20000; round++) {
      final bytes = Uint8List.fromList([
        ...[0x43, 0x51, 1, random.nextInt(5), 1 + random.nextInt(2)],
        for (var i = random.nextInt(200); i > 0; i--) random.nextInt(256),
      ]);
      try {
        expect(encodeEnvelope(decodeEnvelope(bytes)), bytes);
      } on FormatException {
        // Good.
      }
    }
  });

  test('Base45 follows RFC 9285', () {
    const examples = {
      'AB': 'BB8',
      'Hello!!': '%69 VD92EX0',
      'base-45': 'UJCLQE7W581',
      'ietf!': 'QED8WEX0',
    };
    examples.forEach((plain, encoded) {
      expect(base45Encode(utf8.encode(plain)), encoded);
      expect(base45Decode(encoded), utf8.encode(plain));
    });
    for (final bad in ['A', 'GGW', ':::', '::', 'ab', 'AB\u{1F600}', 'BB8A']) {
      expect(() => base45Decode(bad), throwsFormatException, reason: bad);
    }
  });

  test('texts that are not ours are left alone, damaged ones refused', () {
    expect(envelopeFromText('https://example.com'), isNull);
    expect(envelopeFromText('cqr1:BB8'), isNull);
    expect(envelopeFromText(''), isNull);
    expect(() => envelopeFromText('CQR1:~'), throwsFormatException);
    expect(
      () => envelopeFromText('CQR1:${'0' * 3000000}'),
      throwsFormatException,
    );
  });

  test('the hash tree has the shape of RFC 6962', () {
    Uint8List node(Uint8List a, Uint8List b) => sha256Of([1, ...a, ...b]);
    // The definition: split at the largest power of two below the count.
    Uint8List root(List<Uint8List> leaves) {
      if (leaves.length == 1) return leaves.single;
      var split = 1;
      while (split * 2 < leaves.length) {
        split *= 2;
      }
      return node(root(leaves.sublist(0, split)), root(leaves.sublist(split)));
    }

    for (var count = 1; count <= 40; count++) {
      final leaves = [
        for (var i = 0; i < count; i++) merkleLeaf(Uint8List.fromList([i])),
      ];
      final tree = MerkleTree(leaves);
      expect(tree.root, root(leaves));
      for (var i = 0; i < count; i++) {
        final proof = tree.proof(i);
        Uint8List? rootFor(int index, List<Uint8List> proof) => merkleRoot(
          leaf: leaves[i],
          index: index,
          count: count,
          proof: proof,
        );
        expect(rootFor(i, proof), tree.root);
        expect(rootFor(i, [...proof, leaves[0]]), isNull);
        if (proof.isNotEmpty) expect(rootFor(i, proof.sublist(1)), isNull);
        for (var other = -1; other <= count; other++) {
          if (other != i) expect(rootFor(other, proof), isNot(tree.root));
        }
      }
    }
    expect(merkleProofLength(0, 0xffffffff), 32);
  });
}
