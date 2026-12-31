import 'dart:async';
import 'dart:io';

import 'package:color_qr/main.dart' as app;
import 'package:color_qr/src/color/code_reader.dart';
import 'package:color_qr/src/core/envelope.dart';
import 'package:color_qr/src/core/envelope_codec.dart';
import 'package:color_qr/src/core/verifier.dart';
import 'package:color_qr/src/ui/code_card.dart';
import 'package:color_qr/src/ui/make_codes.dart';
import 'package:color_qr/src/ui/modules.dart';
import 'package:color_qr/src/ui/parts.dart';
import 'package:color_qr/src/ui/result_screen.dart';
import 'package:color_qr/src/ui/scanned.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

/// Makes, signs and reads codes in the iPhone simulator, with the real key
/// store and the real C and C++ code. At each stop it answers on port 8127
/// with the picture's name and waits until tool/take_pictures.sh has
/// photographed the screen and asks for `/next`.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('signs and reads codes on an iPhone', (tester) async {
    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> until(Finder finder) async {
      for (var i = 0; i < 200 && finder.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(finder, findsWidgets);
      await settle();
    }

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 8127);
    var name = '';
    var taken = Completer<void>();
    server.listen((request) async {
      if (request.uri.path == '/next') {
        name = '';
        if (!taken.isCompleted) taken.complete();
      }
      request.response.write(name);
      await request.response.close();
    });
    Future<void> picture(String next) async {
      FocusManager.instance.primaryFocus?.unfocus();
      await settle();
      taken = Completer<void>();
      name = next;
      await taken.future.timeout(const Duration(minutes: 1));
    }

    Future<void> tap(Finder finder) async {
      await until(finder);
      await tester.ensureVisible(finder.last);
      await settle();
      await tester.tap(finder.last);
      await settle();
    }

    Future<void> write(String label, String text) async {
      final field = find.descendant(
        of: find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.label == label,
        ),
        matching: find.byType(TextField),
      );
      await until(field);
      await tester.ensureVisible(field);
      await tester.enterText(field, text);
      await settle();
    }

    Future<void> back() async {
      await tester.pageBack();
      await settle();
    }

    await app.main();
    await until(find.text('Skip'));
    await picture('5-is-it-real');
    await tap(find.text('Skip'));

    final context = tester.element(find.text('Create'));
    final parts = PartsScope.read(context);
    final vault = parts.vault;
    // The simulator may still hold the key of an earlier run.
    await vault.eraseAll();
    await settle();

    /// Reads the picture of a code, as from Photos, and checks it.
    Future<Scanned> read(CodeSource source) async {
      final png = await parts.work(pictureJob(source, 1600));
      final found = await CodeReader().readImage(png);
      expect(found, isNotNull);
      return Scanned.read(found!);
    }

    CheckStatus statusOf(Scanned scanned) =>
        check(scanned.envelope!, trust: vault, now: DateTime.now()).status;

    void show(Scanned scanned) =>
        unawaited(openScreen<void>(context, ResultScreen(scanned: scanned)));

    await tap(find.text('Create'));
    await picture('3-create');
    await tap(find.text('Signed code'));
    await write('Title', 'Swimming certificate');
    await write('What it says', 'Mia Lee swam 100 meters.');
    await tap(find.text('Sign and make the code'));
    await write('Your name, or the name of your group', 'Green Hill School');
    await tap(find.text('Make my key'));
    await until(find.byType(CodePicture));
    await picture('2-color-code');

    final signed = await read(
      CodeSource.envelope(vault.made.single.envelopes.single, isColor: true),
    );
    expect(statusOf(signed), CheckStatus.genuine);
    // The key is still there when the app starts again.
    expect((await vault.signer()).keyId, vault.me!.keyId);
    await back();
    show(signed);
    await until(find.text('Genuine'));
    await picture('1-genuine');
    await back();

    final signer = await vault.signer();
    final batch = await parts.work(
      batchJob(signer, 'Summer concert', [
        for (var i = 1; i <= 100; i++)
          Claims(title: 'Seat $i', content: 'Row A', issuedAt: DateTime.now()),
      ]),
    );
    final signature = await read(CodeSource.envelope(batch[0], isColor: true));
    final ticket = await read(CodeSource.envelope(batch[42], isColor: false));
    expect(statusOf(ticket), CheckStatus.needsBatch);
    await vault.addBatch(signature.envelope! as BatchSignatureEnvelope);
    expect(statusOf(ticket), CheckStatus.genuine);
    // One changed letter.
    final fake = decodeEnvelope(batch[42]) as BatchItemEnvelope;
    final changed = BatchItemEnvelope(
      algorithm: fake.algorithm,
      keyId: fake.keyId,
      batchId: fake.batchId,
      salt: fake.salt,
      index: fake.index,
      count: fake.count,
      claims: Claims(
        title: 'Seat 1',
        content: fake.claims.content,
        issuedAt: fake.claims.issuedAt,
      ),
      proof: fake.proof,
    );
    show(Scanned(id: 'changed', envelope: changed));
    await until(find.text('Changed or fake'));
    await picture('4-changed');
    await back();

    await tap(find.byTooltip('Menu'));
    await picture('6-menu');
    await tap(find.text('Buy me a coffee'));
    await picture('review-coffee');
    await server.close(force: true);
  }, timeout: const Timeout(Duration(minutes: 10)));
}
