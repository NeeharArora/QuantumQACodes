import 'package:color_qr/src/color/code_image.dart';
import 'package:color_qr/src/core/envelope.dart';
import 'package:color_qr/src/core/envelope_codec.dart';
import 'package:color_qr/src/core/verifier.dart';
import 'package:color_qr/src/ui/code_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'screens_support.dart';

Finder field(String label) => find.descendant(
  of: find.byWidgetPredicate(
    (w) => w is Semantics && w.properties.label == label,
  ),
  matching: find.byType(TextField),
);

Future<void> write(WidgetTester tester, String label, String text) async {
  await tester.ensureVisible(field(label));
  await tester.enterText(field(label), text);
  await tester.pump();
}

CodeGrid? gridOnScreen(WidgetTester tester) =>
    tester.widget<CodePicture>(find.byType(CodePicture)).grid;

CheckStatus statusOf(World world, Envelope envelope) =>
    check(envelope, trust: world.vault, now: now).status;

void main() {
  setUpAll(loadFonts);
  setUp(() => now = DateTime(2026, 12, 25, 9, 41));

  phoneTest('an ordinary link, saved and shared', (tester) async {
    final world = await open(tester);
    await tapText(tester, 'Create');
    await shot(tester, '30_create');
    await tapText(tester, 'Ordinary code');
    await tapText(tester, 'Make the code');
    expect(find.text('Please write an address.'), findsOne);
    await write(tester, 'Web address', 'not a link');
    await tapText(tester, 'Make the code');
    expect(find.textContaining('This is not a web address'), findsOne);
    await write(tester, 'Web address', 'example.com/a');
    await shot(tester, '31_ordinary');
    await tapText(tester, 'Make the code');
    expect(world.vault.made.single.plainText, 'https://example.com/a');
    expect(gridOnScreen(tester), isNotNull);
    await shot(tester, '32_ordinary_code');
    await tapText(tester, 'Save to Photos');
    expect(world.saved.keys.single, 'example-com');
    await tapText(tester, 'Share the picture');
    expect(world.shared.values.single, isNotEmpty);
  });

  phoneTest('text, Wi-Fi and contact', (tester) async {
    final world = await open(tester);
    Future<void> begin(String kind) async {
      await tapText(tester, 'Create');
      await tapText(tester, 'Ordinary code');
      await tapText(tester, kind);
    }

    await begin('Text');
    await write(tester, 'Text', 'x' * 3000);
    await tapText(tester, 'Make the code');
    expect(find.textContaining('too long for one code'), findsOne);
    await tapText(tester, 'OK');
    await write(tester, 'Text', 'Hello\nyou');
    await tapText(tester, 'Make the code');
    expect(world.vault.made.first.title, 'Hello');
    await tester.pageBack();
    await settle(tester);

    await begin('Wi-Fi');
    await write(tester, 'Network name', 'Cafe; Sun');
    await write(tester, 'Password', 'short');
    await tapText(tester, 'Make the code');
    expect(find.textContaining('at least 8'), findsOne);
    await write(tester, 'Password', 'se:cret99');
    await tapText(tester, 'Make the code');
    expect(
      world.vault.made.first.plainText,
      r'WIFI:T:WPA;S:Cafe\; Sun;P:se\:cret99;;',
    );
    await tester.pageBack();
    await settle(tester);

    await begin('Contact');
    await write(tester, 'Name', 'Mia Lee');
    await write(tester, 'Phone, if you like', '+1 555 0100');
    await tapText(tester, 'Make the code');
    expect(world.vault.made.first.plainText, contains('TEL:+1 555 0100'));
  });

  phoneTest('the first signed code makes the key', (tester) async {
    final world = await open(tester);
    await tapText(tester, 'Create');
    await tapText(tester, 'Signed code');
    await write(tester, 'Title', 'Swimming certificate');
    await write(tester, 'What it says', 'Mia Lee swam 100 meters.');
    await tapText(tester, 'Choose a day');
    await shot(tester, '34_day');
    await tapText(tester, '31');
    await tapText(tester, 'OK');
    expect(find.textContaining('Dec 31, 2026'), findsOne);
    await shot(tester, '33_signed');
    await tapText(tester, 'Sign and make the code');
    expect(find.text('Your name and key'), findsOne);
    await tapText(tester, 'Make my key');
    expect(find.text('Please write a name.'), findsOne);
    await write(
      tester,
      'Your name, or the name of your group',
      'Green Hill School',
    );
    await shot(tester, '35_maker');
    await tapText(tester, 'Make my key');
    expect(world.vault.me!.name, 'Green Hill School');
    expect(world.vault.me!.algorithm, SignatureAlgorithm.mlDsa44);
    final made = world.vault.made.single;
    expect(made.isColor, isTrue);
    expect(find.textContaining('Color codes need this app'), findsOne);
    final grid = gridOnScreen(tester)!;
    expect(grid.argb.toSet().length, greaterThan(2));
    await shot(tester, '36_signed_code', isStable: false);
    final envelope = decodeEnvelope(made.envelopes.single) as SignedEnvelope;
    expect(statusOf(world, envelope), CheckStatus.genuine);
    expect(
      envelope.claims.expiresAt!.toLocal(),
      DateTime(2026, 12, 31, 23, 59, 59),
    );
  });

  phoneTest('turning back at the key keeps the form', (tester) async {
    final world = await open(tester);
    await tapText(tester, 'Create');
    await tapText(tester, 'Signed code');
    await write(tester, 'Title', 'Certificate');
    await tapText(tester, 'Sign and make the code');
    await tester.pageBack();
    await settle(tester);
    expect(find.text('Certificate'), findsOne);
    expect(find.text('Sign and make the code'), findsOne);
    expect(world.vault.made, isEmpty);
  });

  phoneTest('black and white holds less', (tester) async {
    final world = await open(tester, me: 'Mia');
    await tapText(tester, 'Create');
    await tapText(tester, 'Signed code');
    await write(tester, 'Title', 'Letter');
    await write(tester, 'What it says', 'word ' * 200);
    await tapText(tester, 'Black and white');
    await tapText(tester, 'Sign and make the code');
    expect(find.textContaining('or choose color'), findsOne);
    await tapText(tester, 'OK');
    expect(world.vault.made, isEmpty);
    await write(tester, 'What it says', 'Hello');
    await tapText(tester, 'Sign and make the code');
    expect(world.vault.made.single.isColor, isFalse);
    expect(gridOnScreen(tester)!.argb.toSet(), hasLength(2));
  });

  phoneTest('the strongest key is only for color', (tester) async {
    final world = await open(
      tester,
      me: 'Mia',
      algorithm: SignatureAlgorithm.mlDsa65,
    );
    await tapText(tester, 'Create');
    await tapText(tester, 'Signed code');
    expect(find.text('Black and white'), findsNothing);
    await write(tester, 'Title', 'Letter');
    await tapText(tester, 'Sign and make the code');
    expect(world.vault.made.single.isColor, isTrue);
  });

  phoneTest('a batch of tickets', (tester) async {
    final world = await open(tester, me: 'Green Hill School');
    await tapText(tester, 'Create');
    await tapText(tester, 'Batch');
    await tapText(tester, 'Sign and make the codes');
    expect(find.text('Please write a name.'), findsOne);
    expect(find.text('Please write at least one line.'), findsOne);
    await write(tester, 'Name of the batch', 'School concert');
    await write(
      tester,
      'One item on each line',
      'Seat 1, Mia Lee\nSeat 2, Ben, Cole\n\nSeat 3\tAna',
    );
    expect(find.textContaining('3 items so far'), findsOne);
    await shot(tester, '37_batch');
    await tapText(tester, 'Sign and make the codes');
    final made = world.vault.made.single;
    expect(made.envelopes, hasLength(4));
    final items = [
      for (final e in made.envelopes.skip(1))
        decodeEnvelope(e) as BatchItemEnvelope,
    ];
    expect(items[1].claims.content, 'Ben, Cole');
    expect(items[2].claims.content, 'Ana');
    for (final item in items) {
      expect(statusOf(world, item), CheckStatus.genuine);
    }
    await shot(tester, '38_batch_code', isStable: false);
    await tapText(tester, 'Share all 4 pictures');
    expect(world.shared.keys, [
      'batch-code-School-concert',
      '1-Seat-1',
      '2-Seat-2',
      '3-Seat-3',
    ]);
    await tapText(tester, 'Seat 2');
    expect(gridOnScreen(tester)!.version, lessThan(20));
    await shot(tester, '39_item', isStable: false);
  });

  phoneTest('a list can be too long', (tester) async {
    await open(tester, me: 'Mia');
    await tapText(tester, 'Create');
    await tapText(tester, 'Batch');
    await write(tester, 'Name of the batch', 'Big');
    await write(
      tester,
      'One item on each line',
      [for (var i = 0; i < 1001; i++) 'Seat $i'].join('\n'),
    );
    await tapText(tester, 'Sign and make the codes');
    expect(find.textContaining('up to 1,000.'), findsAtLeast(1));
    expect(find.textContaining('has 1001 lines'), findsOne);
  });

  phoneTest('My codes: view again and delete', (tester) async {
    final world = await open(tester);
    await tapText(tester, 'My codes');
    expect(find.textContaining('Nothing here yet'), findsOne);
    await tapText(tester, 'Create');
    await tapText(tester, 'Ordinary code');
    await write(tester, 'Web address', 'example.com');
    await tapText(tester, 'Make the code');
    await tester.pageBack();
    await settle(tester);
    await tapText(tester, 'My codes');
    await shot(tester, '40_my_codes');
    await tapText(tester, 'example.com');
    await tapText(tester, 'Delete');
    await tapText(tester, 'Cancel');
    expect(world.vault.made, hasLength(1));
    await tapText(tester, 'Delete');
    await tapText(tester, 'Delete');
    await settle(tester);
    expect(world.vault.made, isEmpty);
    expect(find.textContaining('Nothing here yet'), findsOne);
  });
}
