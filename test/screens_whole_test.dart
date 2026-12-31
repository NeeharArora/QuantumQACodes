import 'package:color_qr/src/color/code_reader.dart';
import 'package:color_qr/src/core/envelope.dart';
import 'package:color_qr/src/ui/make_codes.dart';
import 'package:color_qr/src/ui/scanned.dart';
import 'package:flutter_test/flutter_test.dart';

import 'screens_support.dart';

/// The pictures that the app saves can be read by the app.
void main() {
  Future<Scanned?> thereAndBack(CodeSource source, int pixels) async {
    final result = await CodeReader().readImage(pictureJob(source, pixels)());
    return result == null ? null : Scanned.read(result);
  }

  test('a signed color code', () async {
    final envelope = signJob(school, claims(), isColor: true)();
    final scanned = await thereAndBack(
      CodeSource.envelope(envelope, isColor: true),
      1600,
    );
    expect(
      (scanned!.envelope! as SignedEnvelope).claims.title,
      'Swimming certificate',
    );
  });

  test('a signed black-and-white code', () async {
    final envelope = signJob(school, claims(), isColor: false)();
    final scanned = await thereAndBack(
      CodeSource.envelope(envelope, isColor: false),
      1600,
    );
    expect(scanned!.envelope, isA<SignedEnvelope>());
  });

  test('a ticket and its batch code', () async {
    final batch = batchJob(school, 'Concert', [claims(), claims()])();
    final signature = await thereAndBack(
      CodeSource.envelope(batch[0], isColor: true),
      1600,
    );
    expect(signature!.envelope, isA<BatchSignatureEnvelope>());
    final item = await thereAndBack(
      CodeSource.envelope(batch[1], isColor: false),
      800,
    );
    expect(item!.envelope, isA<BatchItemEnvelope>());
  });

  test('an ordinary code', () async {
    final scanned = await thereAndBack(
      const CodeSource.text('https://example.com/ä'),
      1600,
    );
    expect(scanned!.text, 'https://example.com/ä');
  });
}
