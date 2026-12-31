import 'package:color_qr/src/color/code_image.dart';
import 'package:color_qr/src/data/vault.dart';
import 'package:color_qr/src/ui/coffee_screen.dart';
import 'package:color_qr/src/ui/content.dart';
import 'package:color_qr/src/ui/make_codes.dart';
import 'package:color_qr/src/ui/parts.dart';
import 'package:color_qr/src/ui/pictures.dart';
import 'package:color_qr/src/ui/safe_text.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'screens_support.dart';

Future<void> openMenu(WidgetTester tester) async {
  // It may be scrolled out of sight.
  if (find.byTooltip('Menu').evaluate().isEmpty) {
    await tester.drag(
      find.byType(Scrollable).hitTestable().first,
      const Offset(0, 2000),
    );
    await settle(tester);
  }
  await tapOn(tester, find.byTooltip('Menu'));
}

Future<void> back(WidgetTester tester) async {
  await tester.pageBack();
  await settle(tester);
}

/// Puts something in every list.
Future<void> fill(WidgetTester tester, World world) async {
  await trustSchool(tester, world);
  await tester.runAsync(() async {
    await world.vault.addBatch(
      school.signBatch('Summer concert 2027', [claims()]).signature,
    );
    await world.vault.addMade(
      MadeCode(
        title: 'www.example.com',
        madeAt: now,
        plainText: 'https://www.example.com',
      ),
    );
  });
  await settle(tester);
}

/// Goes down to the end of the page, so that everything is laid out.
Future<void> scrollThrough(WidgetTester tester) async {
  final list = find.byType(Scrollable).hitTestable();
  if (list.evaluate().isEmpty) return;
  for (var i = 0; i < 6; i++) {
    await tester.drag(list.first, const Offset(0, -900), warnIfMissed: false);
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadFonts);
  setUp(() => now = DateTime(2026, 12, 25, 9, 41));

  phoneTest('the first run explains, and never again', (tester) async {
    final world = await open(tester, seenIntro: false);
    await shot(tester, '50_intro');
    expect(world.running, isEmpty);
    await tapText(tester, 'Next');
    await tapText(tester, 'Next');
    await shot(tester, '51_intro_last');
    await tapText(tester, 'Start');
    expect(find.text('Point at a code'), findsOne);
    expect(world.parts.intro.isSeen, isTrue);
  });

  phoneTest('the first run can be skipped', (tester) async {
    await open(tester, seenIntro: false);
    await tapText(tester, 'Skip');
    expect(find.text('Point at a code'), findsOne);
  });

  phoneTest('my identity code and a new name', (tester) async {
    final world = await open(tester, me: 'Green Hill School');
    await openMenu(tester);
    await shot(tester, '52_menu');
    await tapText(tester, 'My name and key');
    expect(find.text('Fingerprint'), findsOne);
    await shot(tester, '53_identity', isStable: false);
    await tapText(tester, 'Change my name');
    await tester.enterText(find.byType(TextField), 'Hill School');
    await tapText(tester, 'Save');
    expect(world.vault.me!.name, 'Hill School');
    expect(find.text('Hill School'), findsOne);
  });

  phoneTest('forgetting makers and batches', (tester) async {
    final world = await open(tester, me: 'Me');
    await fill(tester, world);
    await openMenu(tester);
    await tapText(tester, 'Batches');
    await tapText(tester, 'Remove');
    await tapText(tester, 'Remove');
    expect(world.vault.batches, isEmpty);
    await back(tester);
    await tapText(tester, 'Trusted issuers');
    await tapText(tester, 'Green Hill School');
    await tapText(tester, 'Stop trusting');
    await tapText(tester, 'Stop trusting');
    await settle(tester);
    expect(world.vault.issuers, isEmpty);
    expect(find.textContaining('Nobody yet'), findsOne);
  });

  phoneTest('erase everything asks first', (tester) async {
    final world = await open(tester, me: 'Me');
    await openMenu(tester);
    await tapText(tester, 'Erase everything');
    await tapText(tester, 'Cancel');
    expect(world.vault.me, isNotNull);
    await tapText(tester, 'Erase everything');
    await tapText(tester, 'Erase');
    expect(world.vault.me, isNull);
  });

  phoneTest('coffee is on every tab and blocks nothing', (tester) async {
    await open(tester);
    for (final tab in ['Scan', 'Create', 'My codes']) {
      await tapText(tester, tab);
      expect(find.byType(CoffeeButton).hitTestable(), findsOne);
    }
    await tapOn(tester, find.byType(CoffeeButton).hitTestable());
    expect(find.byType(CoffeeScreen), findsOne);
  });

  phoneTest('dark', (tester) async {
    final world = await open(tester, dark: true, me: 'Me');
    await fill(tester, world);
    await shot(tester, '60_dark_scan');
    await tapText(tester, 'Create');
    await shot(tester, '61_dark_create');
    await tapText(tester, 'My codes');
    await tapText(tester, 'www.example.com');
    await shot(tester, '62_dark_code');
  });

  const sizes = [
    (Size(320, 568), 1.0),
    (Size(320, 568), 3.1),
    (Size(375, 812), 1.35),
    (Size(440, 956), 3.1),
    (Size(834, 1194), 1.0),
    (Size(1194, 834), 1.0),
  ];
  for (final (size, text) in sizes) {
    final name = '${size.width.round()}_text_$text';
    // An overflow anywhere makes a test fail.
    phoneTest('every screen fits: $name', (tester) async {
      final semantics = tester.ensureSemantics();
      final world = await open(
        tester,
        size: size,
        text: text,
        me: 'Green Hill School',
        seenIntro: false,
      );
      await shot(tester, '70_intro_$name');
      await tapText(tester, 'Skip');
      await fill(tester, world);
      await shot(tester, '71_scan_$name');
      for (final code in [
        school.sign(claims(until: DateTime(2027))),
        school.identity('Green Hill School'),
      ]) {
        await seeEnvelope(tester, world, code);
        await shot(tester, '72_result_${code.runtimeType}_$name');
        await scrollThrough(tester);
        await tapText(tester, 'Done');
      }
      await seeText(
        tester,
        world,
        'https://a@xn--very-long-name-43d.example/a',
      );
      await scrollThrough(tester);
      await tapText(tester, 'Open website');
      await tapText(tester, 'Cancel');
      await tapText(tester, 'Done');

      await tapText(tester, 'Create');
      await scrollThrough(tester);
      for (final kind in ['Signed code', 'Batch', 'Ordinary code']) {
        await tapText(tester, kind);
        if (kind == 'Signed code') {
          await shot(tester, '73_signed_$name');
          await tapText(tester, 'Choose a day');
          await tapText(tester, 'Cancel');
        }
        await scrollThrough(tester);
        if (kind == 'Ordinary code') {
          for (final pill in ['Text', 'Contact', 'Wi-Fi']) {
            await tapText(tester, pill);
          }
        }
        await back(tester);
      }
      await tapText(tester, 'My codes');
      await tapText(tester, 'www.example.com');
      await shot(tester, '74_code_$name');
      await scrollThrough(tester);
      await back(tester);

      await openMenu(tester);
      await shot(tester, '75_menu_$name');
      for (final item in [
        'My name and key',
        'Trusted issuers',
        'Batches',
        'How it works',
        'Privacy',
        'Support',
      ]) {
        await tapText(tester, item);
        await scrollThrough(tester);
        await back(tester);
      }
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      semantics.dispose();
    });
  }

  phoneTest('Reduce Motion turns pages at once', (tester) async {
    await open(tester, seenIntro: false);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(reduceMotion: true);
    await tester.pump();
    await tester.tap(find.text('Next'));
    await tester.pump();
    await tester.pump();
    expect(_isBetweenPages(tester), isFalse);
  });

  phoneTest('sources and licenses name the trademark', (tester) async {
    await open(tester);
    await openMenu(tester);
    await tapText(tester, 'Sources and licenses');
    expect(find.textContaining('DENSO WAVE'), findsOne);
  });

  test('the heavy work runs in the background', () async {
    final envelope = await workInBackground(
      signJob(school, claims(), isColor: true),
    );
    final source = CodeSource.envelope(envelope, isColor: true);
    expect((await workInBackground(gridJob(source))).size, greaterThan(100));
    final names = await workInBackground(
      batchJob(school, 'Big', [
        for (var i = 0; i < 1000; i++) claims(title: 'Seat $i'),
      ]),
    );
    expect(names, hasLength(1001));
    final long = claims(content: 'x' * 9000);
    await expectLater(
      workInBackground(signJob(school, long, isColor: true)),
      throwsA(isA<TooLongException>()),
    );
  });

  test('addresses', () {
    LinkContent? read(String s) => LinkContent.read(s);
    expect(read('https://a.com/x')!.parts, ('https://', 'a.com', '/x'));
    expect(read('http://a.com:80/')!.warnings, hasLength(1));
    expect(read('https://good.com@evil.com/')!.parts.$2, 'evil.com');
    expect(read('https://good.com@evil.com/')!.warnings, hasLength(1));
    expect(read('https://аpple.com')!.warnings, hasLength(1));
    expect(read('https://[::1]/a')!.parts, ('https://', '[::1]', '/a'));
    expect(read('tel:+15550100')!.parts, ('tel:', '+15550100', ''));
    expect(read('mailto:a@b.c?subject=x')!.parts, (
      'mailto:',
      'a@b.c',
      '?subject=x',
    ));
    for (final bad in [
      r'https://good.com\@evil.com',
      'https://a.com/ b',
      'https://a\u202Eb.com',
      'file:///etc/passwd',
      'app-settings:',
      'https:///x',
      'hello',
    ]) {
      expect(read(bad), isNull, reason: bad);
    }
  });

  test('Wi-Fi and contacts survive the way there and back', () {
    const wifi = WifiContent(name: r'a;b\c,d:"', password: r'p;:\');
    final read = WifiContent.read(wifi.text)!;
    expect((read.name, read.password), (wifi.name, wifi.password));
    const contact = ContactContent(
      name: 'Lee, Mia; Dr.',
      phone: '1',
      email: 'e',
    );
    final person = ContactContent.read(contact.text)!;
    expect((person.name, person.phone, person.email), (contact.name, '1', 'e'));
  });

  test('safe text and file names', () {
    expect(safeText('a\u202Eb\u0000c\r\nd'), 'a\uFFFDb\uFFFDc\nd');
    expect(safeText('👩‍👧 नमस्ते'), '👩‍👧 नमस्ते');
    expect(safeText('a\u{E0041}b'), 'a\uFFFDb');
    expect(fileName('../../a b/c?'), 'a-b-c');
    expect(fileName('...'), 'code');
  });
}

bool _isBetweenPages(WidgetTester tester) {
  final page = tester.widget<PageView>(find.byType(PageView)).controller!.page!;
  return page != page.roundToDouble();
}
