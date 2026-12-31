import 'dart:typed_data';

import 'package:color_qr/src/color/code_reader.dart';
import 'package:color_qr/src/core/envelope.dart';
import 'package:color_qr/src/core/envelope_codec.dart';
import 'package:color_qr/src/core/signer.dart';
import 'package:color_qr/src/ui/camera.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'screens_support.dart';

/// The same envelope with other claims, as a forger would make it.
SignedEnvelope forged(SignedEnvelope real) => SignedEnvelope(
  algorithm: real.algorithm,
  keyId: real.keyId,
  claims: claims(content: 'Mia Lee swam 900 meters.'),
  signature: real.signature,
);

void main() {
  setUpAll(loadFonts);
  setUp(() => now = DateTime(2026, 12, 25, 9, 41));

  phoneTest('genuine, and then already scanned', (tester) async {
    final world = await open(tester);
    await trustSchool(tester, world);
    await shot(tester, '01_scan');
    final code = school.sign(claims(until: DateTime(2027, 12, 31, 23, 59)));
    await seeEnvelope(tester, world, code);
    expect(find.text('Genuine'), findsOne);
    expect(find.text('Green Hill School'), findsOne);
    expect(find.text('Swimming certificate'), findsOne);
    expect(find.text('Already scanned on this phone'), findsNothing);
    // The camera rests behind the result.
    expect(world.running, isEmpty);
    await shot(tester, '10_genuine');
    await tapText(tester, 'Done');
    expect(world.running, hasLength(1));

    // Still in front of the camera: it doesn't open again by itself.
    await seeEnvelope(tester, world, code);
    expect(find.text('Genuine'), findsNothing);

    now = now.add(const Duration(minutes: 5));
    await seeEnvelope(tester, world, code);
    expect(find.text('Genuine'), findsOne);
    expect(find.text('Already scanned on this phone'), findsOne);
    expect(find.textContaining('Dec 25, 2026 at 9:41'), findsOne);
    await shot(tester, '11_already_scanned');
  });

  phoneTest('expired', (tester) async {
    final world = await open(tester);
    await trustSchool(tester, world);
    final code = school.sign(claims(until: DateTime(2026, 12, 24)));
    await seeEnvelope(tester, world, code);
    expect(find.text('Expired'), findsOne);
    expect(find.textContaining('Ended Dec 24, 2026'), findsOne);
    await shot(tester, '12_expired');
    await tapText(tester, 'Done');
    now = now.add(const Duration(minutes: 5));
    await seeEnvelope(tester, world, code);
    expect(find.text('Already scanned on this phone'), findsNothing);
  });

  phoneTest('changed or fake hides what it says', (tester) async {
    final world = await open(tester);
    await trustSchool(tester, world);
    await seeEnvelope(tester, world, forged(school.sign(claims())));
    expect(find.text('Changed or fake'), findsOne);
    expect(find.text('Genuine'), findsNothing);
    expect(find.textContaining('900 meters'), findsNothing);
    await shot(tester, '13_changed');
    await tapText(tester, 'Show what it says anyway');
    expect(find.textContaining('900 meters'), findsOne);
    expect(find.text('Don’t trust this text'), findsOne);
  });

  phoneTest('unknown issuer proves nothing and tells how to add', (
    tester,
  ) async {
    final world = await open(tester);
    await seeEnvelope(tester, world, school.sign(claims()));
    expect(find.text('Unknown issuer'), findsOne);
    expect(find.text('It says, but this is not proven:'), findsOne);
    expect(world.vault.issuers, isEmpty);
    await shot(tester, '14_unknown');
    await tapText(tester, 'How to add the maker');
    expect(find.text('3. Compare the fingerprint'), findsOne);
  });

  phoneTest('identity: compare, trust, then their codes are genuine', (
    tester,
  ) async {
    final world = await open(tester);
    await seeEnvelope(tester, world, school.identity('Green Hill School'));
    expect(find.text('Identity code'), findsOne);
    expect(find.textContaining('Anyone can type any name'), findsOne);
    await shot(tester, '15_identity');
    await tapText(tester, 'It matches, trust');
    await tester.enterText(find.byType(TextField), 'Mia’s school');
    await tapText(tester, 'Trust');
    expect(world.vault.issuers.single.name, 'Mia’s school');
    expect(find.textContaining('You trust this maker as'), findsOne);
    await tapText(tester, 'Done');
    await seeEnvelope(tester, world, school.sign(claims()));
    expect(find.text('Genuine'), findsOne);
    expect(find.text('Mia’s school'), findsOne);
  });

  phoneTest('a known name with another key is suspicious', (tester) async {
    final world = await open(tester);
    await trustSchool(tester, world);
    final other = Signer(
      algorithm: SignatureAlgorithm.mlDsa65,
      seed: Uint8List(32),
    );
    await seeEnvelope(tester, world, other.identity('green hill  school'));
    expect(find.text('Same name, different key'), findsOne);
    await shot(tester, '16_same_name');
  });

  phoneTest('batch code first, then the item', (tester) async {
    final world = await open(tester);
    await trustSchool(tester, world);
    final batch = school.signBatch('School concert', [
      for (var i = 1; i < 4; i++) claims(title: 'Seat $i'),
    ]);
    await seeEnvelope(tester, world, batch.items[1]);
    expect(find.text('Scan the batch code first'), findsOne);
    await shot(tester, '17_needs_batch');
    await tapText(tester, 'Done');
    await seeEnvelope(tester, world, batch.signature);
    expect(find.text('Batch code'), findsOne);
    await tapText(tester, 'Save this batch');
    expect(world.vault.batches, hasLength(1));
    expect(find.textContaining('Saved. Now you can scan'), findsOne);
    await shot(tester, '18_batch_saved', isStable: false);
    await tapText(tester, 'Done');
    now = now.add(const Duration(minutes: 1));
    await seeEnvelope(tester, world, batch.items[1]);
    expect(find.text('Genuine'), findsOne);
    expect(find.text('Seat 2'), findsOne);
    expect(find.textContaining('Number 2 of 3'), findsOne);
  });

  phoneTest('an ordinary link opens only after a question', (tester) async {
    final world = await open(tester);
    await seeText(tester, world, 'https://user:pw@xn--pple-43d.com/login?a=1');
    expect(find.text('Not signed'), findsOne);
    expect(find.textContaining('special letters'), findsOne);
    expect(find.textContaining('extra text before'), findsOne);
    await shot(tester, '19_link');
    await tapText(tester, 'Open website');
    expect(world.opened, isEmpty);
    await shot(tester, '20_link_question');
    await tapText(tester, 'Cancel');
    expect(world.opened, isEmpty);
    await tapText(tester, 'Open website');
    await tapText(tester, 'Open');
    expect(world.opened.single.host, 'xn--pple-43d.com');
  });

  phoneTest('a link in a genuine code opens at once', (tester) async {
    final world = await open(tester);
    await trustSchool(tester, world);
    final code = school.sign(claims(content: 'https://school.example/mia'));
    await seeEnvelope(tester, world, code);
    await tapText(tester, 'Open website');
    expect(world.opened.single.toString(), 'https://school.example/mia');
  });

  phoneTest('dangerous addresses are only text', (tester) async {
    final world = await open(tester);
    await seeText(tester, world, 'javascript:alert(1)');
    expect(find.text('javascript:alert(1)'), findsOne);
    expect(find.text('Open website'), findsNothing);
  });

  phoneTest('Wi-Fi shows the name and copies the password', (tester) async {
    final world = await open(tester);
    await seeText(tester, world, r'WIFI:T:WPA;S:Cafe\; Sun;P:se\:cret99;;');
    expect(find.text('Cafe; Sun'), findsOne);
    expect(find.text('se:cret99'), findsOne);
    expect(find.text('Copy password'), findsOne);
    await shot(tester, '21_wifi');
  });

  phoneTest('hidden characters become visible', (tester) async {
    final world = await open(tester);
    await trustSchool(tester, world);
    final code = school.sign(
      claims(title: 'Pay\u202Eeno', content: 'one\u2066two'),
    );
    await seeEnvelope(tester, world, code);
    expect(find.text('Pay\uFFFDeno'), findsOne);
    expect(find.text('one\uFFFDtwo'), findsOne);
    expect(find.textContaining('hidden characters'), findsOne);
  });

  phoneTest('a damaged code of ours', (tester) async {
    final world = await open(tester);
    final bytes = encodeEnvelope(school.sign(claims()));
    await see(
      tester,
      world,
      ReadResult(envelope: Uint8List.sublistView(bytes, 0, 90)),
    );
    expect(find.text('Can’t read this code'), findsOne);
  });

  phoneTest('the camera stops when it is not needed', (tester) async {
    final world = await open(tester);
    expect(world.running, hasLength(1));
    await tapText(tester, 'Create');
    expect(world.running, isEmpty);
    await tapText(tester, 'Scan');
    expect(world.running, hasLength(1));
    await tapOn(tester, find.byTooltip('Menu').hitTestable());
    expect(world.running, isEmpty);
    await tester.pageBack();
    await settle(tester);
    expect(world.running, hasLength(1));
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await settle(tester);
    expect(world.running, isEmpty);
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await settle(tester);
    expect(world.running, hasLength(1));
  });

  phoneTest('advice, progress and light', (tester) async {
    final world = await open(tester);
    await tester.pump(const Duration(seconds: 6));
    expect(find.text('Move closer and hold still'), findsOne);
    world.progress = 2 / 3;
    await see(tester, world, null);
    expect(find.text('Color code: 2 of 3 parts read'), findsOne);
    await tapOn(tester, find.byTooltip('Turn the light on'));
    expect(find.byTooltip('Turn the light off'), findsOne);
    await shot(tester, '02_scan_progress');
  });

  for (final (problem, title) in [
    (CameraProblem.denied, 'The camera is off'),
    (CameraProblem.missing, 'No camera here'),
  ]) {
    phoneTest('$title, but photos work', (tester) async {
      final world = await open(tester, prepare: (w) => w.problem = problem);
      expect(find.text(title), findsOne);
      await shot(tester, '03_${problem.name}');
      await tapText(tester, 'Choose a photo');
      expect(find.text('No code found'), findsOne);
      world.next = const ReadResult(text: 'Hello');
      await tapText(tester, 'Choose another');
      expect(find.text('Not signed'), findsOne);
      expect(find.text('Hello'), findsOne);
      if (problem == CameraProblem.denied) {
        await tapText(tester, 'Done');
        await tapText(tester, 'Open Settings');
        expect(world.opened.single.scheme, 'app-settings');
      }
    });
  }
}
