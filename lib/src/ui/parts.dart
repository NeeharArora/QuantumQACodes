import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../color/code_reader.dart';
import '../data/vault.dart';
import '../services/coffee.dart';
import 'camera.dart';
import 'pictures.dart';

/// Runs heavy work away from the screens. The tests run it on the spot.
typedef Work = Future<T> Function<T>(FutureOr<T> Function() job);

Future<T> workInBackground<T>(FutureOr<T> Function() job) => Isolate.run(job);

/// Remembers with an empty file that the explanation was seen.
class IntroNote {
  const IntroNote(this._file);
  final File _file;

  bool get isSeen => _file.existsSync();

  void markSeen() {
    try {
      _file.createSync(recursive: true);
    } on FileSystemException {
      // Then it simply shows again next time.
    }
  }
}

/// Opens an address outside the app. False if the phone can't.
Future<bool> openOutside(Uri uri) async {
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } on Exception {
    return false;
  }
}

/// Everything the screens use. The tests put in their own.
class AppParts {
  AppParts({
    required this.vault,
    required this.coffee,
    required this.intro,
    this.pictures = const Pictures(),
    this.makeCamera = PhoneCamera.new,
    this.makeReader = CodeReader.new,
    this.work = workInBackground,
    this.openLink = openOutside,
    this.clock = DateTime.now,
  });

  final Vault vault;
  final Coffee coffee;
  final IntroNote intro;
  final Pictures pictures;
  final ScanCamera Function() makeCamera;
  final CodeReader Function() makeReader;
  final Work work;
  final Future<bool> Function(Uri) openLink;
  final DateTime Function() clock;
}

/// Gives the parts to every screen, and redraws them when the vault changes.
class PartsScope extends InheritedNotifier<Vault> {
  PartsScope({super.key, required this.parts, required super.child})
    : super(notifier: parts.vault);
  final AppParts parts;

  static AppParts of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PartsScope>()!.parts;

  /// For use in callbacks, where nothing has to be redrawn.
  static AppParts read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<PartsScope>()!.parts;
}
