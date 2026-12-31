import 'dart:async';
import 'dart:io';

import 'package:color_qr/src/app.dart';
import 'package:color_qr/src/color/code_reader.dart';
import 'package:color_qr/src/core/envelope.dart';
import 'package:color_qr/src/core/envelope_codec.dart';
import 'package:color_qr/src/core/signer.dart';
import 'package:color_qr/src/data/secret_store.dart';
import 'package:color_qr/src/data/vault.dart';
import 'package:color_qr/src/services/coffee.dart';
import 'package:color_qr/src/services/shop.dart';
import 'package:color_qr/src/ui/camera.dart';
import 'package:color_qr/src/ui/parts.dart';
import 'package:color_qr/src/ui/pictures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

DateTime now = DateTime(2026, 12, 25, 9, 41);

class FakeCamera extends ScanCamera {
  FakeCamera(this.world);
  final World world;
  Future<void> Function(CameraFrame)? onFrame;

  @override
  Future<void> start(Future<void> Function(CameraFrame) onFrame) async {
    if (world.problem case final problem?) throw CameraException4u(problem);
    this.onFrame = onFrame;
    world.running.add(this);
  }

  @override
  Future<void> stop() async => world.running.remove(this);

  @override
  Future<bool> setTorch(bool on) async => world.hasTorch;

  @override
  Widget preview() => const DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF7C8AA5), Color(0xFF2C3547)],
      ),
    ),
  );
}

/// Finds in each frame what the test put in [World.next].
class FakeReader implements CodeReader {
  FakeReader(this.world);
  final World world;

  @override
  double get progress => world.progress;
  @override
  void reset() => world.progress = 0;
  @override
  Future<ReadResult?> readPixels(
    Uint8List bytes, {
    required int width,
    required int height,
    required int rowStride,
    required bool bgra,
  }) async => world.next;
  @override
  Future<ReadResult?> readImage(Uint8List fileBytes) async => world.next;
}

class FakePictures extends Pictures {
  FakePictures(this.world);
  final World world;

  @override
  Future<Uint8List?> pick() async => world.photo;
  @override
  Future<String?> save(Uint8List png, String name) async {
    world.saved[name] = png;
    return null;
  }

  @override
  Future<void> share(
    List<String> names,
    Future<Uint8List> Function(int) make,
    Rect origin,
  ) async {
    for (final (i, name) in names.indexed) {
      world.shared[name] = await make(i);
    }
  }

  @override
  Future<void> shareText(String text, Rect origin) async =>
      world.sharedText = text;
}

/// Everything around the screens.
class World {
  late final Vault vault;
  late final Directory folder;
  late final AppParts parts;

  CameraProblem? problem;
  bool hasTorch = true;
  final running = <FakeCamera>[];
  double progress = 0;
  ReadResult? next;
  Uint8List? photo = Uint8List(1);
  final saved = <String, Uint8List>{};
  final shared = <String, Uint8List>{};
  String? sharedText;
  final opened = <Uri>[];
}

/// A test that runs as on an iPhone.
void phoneTest(String name, WidgetTesterCallback test) => testWidgets(
  name,
  test,
  variant: TargetPlatformVariant.only(TargetPlatform.iOS),
);

/// Run with `--update-goldens` to refresh the pictures in test/shots.
/// With [isStable] off it holds a random key or today's date, so that it is
/// only for looking at.
Future<void> shot(
  WidgetTester tester,
  String name, {
  bool isStable = true,
}) async {
  if (!isStable && !autoUpdateGoldenFiles) return;
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('shots/$name.png'),
  );
}

/// Lets real files be written, and draws what follows.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 3 || i < 80 && tester.hasRunningAnimations; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 8)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.pumpAndSettle();
}

void setSize(WidgetTester tester, Size size, {double text = 1}) {
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  // Small iPhones have a Home button and no notch.
  tester.view.padding = size.height < 700
      ? const FakeViewPadding(top: 40)
      : const FakeViewPadding(top: 118, bottom: 68);
  tester.view.viewPadding = tester.view.padding;
  tester.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
}

/// Opens the app.
Future<World> open(
  WidgetTester tester, {
  Size size = const Size(393, 852),
  double text = 1,
  bool dark = false,
  bool seenIntro = true,
  String? me,
  SignatureAlgorithm algorithm = SignatureAlgorithm.mlDsa44,
  void Function(World)? prepare,
}) async {
  setSize(tester, size, text: text);
  tester.platformDispatcher.platformBrightnessTestValue = dark
      ? Brightness.dark
      : Brightness.light;
  final world = World();
  prepare?.call(world);
  await tester.runAsync(() async {
    world.folder = Directory.systemTemp.createTempSync('color_qr');
    addTearDown(() => world.folder.deleteSync(recursive: true));
    world.vault = await Vault.open(
      folder: Directory('${world.folder.path}/vault'),
      secrets: MemoryStore(),
    );
    if (me != null) await world.vault.createMe(me, algorithm);
  });
  final intro = IntroNote(File('${world.folder.path}/seen'));
  if (seenIntro) intro.markSeen();
  world.parts = AppParts(
    vault: world.vault,
    coffee: Coffee(SimulatedShop())..start(),
    intro: intro,
    pictures: FakePictures(world),
    makeCamera: () => FakeCamera(world),
    makeReader: () => FakeReader(world),
    work: <T>(job) async => job(),
    openLink: (uri) async {
      world.opened.add(uri);
      return true;
    },
    clock: () => now,
  );
  await tester.pumpWidget(ColorQrApp(parts: world.parts));
  await settle(tester);
  return world;
}

Future<void> tapOn(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await settle(tester);
}

Future<void> tapText(WidgetTester tester, String text) =>
    tapOn(tester, find.text(text).last);

/// The camera sees this code.
Future<void> see(WidgetTester tester, World world, ReadResult? result) async {
  world.next = result;
  unawaited(
    world.running.single.onFrame!(
      CameraFrame(
        bytes: Uint8List(4),
        width: 1,
        height: 1,
        rowStride: 4,
        isBgra: true,
      ),
    ),
  );
  await settle(tester);
}

Future<void> seeEnvelope(WidgetTester tester, World world, Envelope envelope) =>
    see(tester, world, ReadResult(envelope: encodeEnvelope(envelope)));

Future<void> seeText(WidgetTester tester, World world, String text) =>
    see(tester, world, ReadResult(text: text));

/// A maker on another phone.
final school = Signer(
  algorithm: SignatureAlgorithm.mlDsa44,
  seed: Uint8List.fromList(List.filled(32, 7)),
);

Claims claims({
  String title = 'Swimming certificate',
  String content = 'Mia Lee swam 100 meters on December 20.',
  DateTime? until,
}) => Claims(
  title: title,
  content: content,
  issuedAt: DateTime(2026, 12, 20, 15),
  expiresAt: until,
);

Future<void> trustSchool(WidgetTester tester, World world) async {
  await tester.runAsync(
    () => world.vault.trust(school.identity('Green Hill School')),
  );
  await settle(tester);
}

/// Only for readable pictures; the phone uses its own system font.
Future<void> loadFonts() async {
  final cache = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts';
  Future<void> sdkFont(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      final data = File('$cache/material_fonts/$f').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(data)));
    }
    await loader.load();
  }

  await sdkFont('MaterialIcons', ['MaterialIcons-Regular.otf']);
  for (final family in [
    'Roboto',
    'CupertinoSystemText',
    'CupertinoSystemDisplay',
  ]) {
    await sdkFont(family, [
      'Roboto-Regular.ttf',
      'Roboto-Medium.ttf',
      'Roboto-Bold.ttf',
    ]);
  }
}
