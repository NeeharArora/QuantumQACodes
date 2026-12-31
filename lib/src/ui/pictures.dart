import 'dart:io';

import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Where the share window points to on an iPad.
Rect originOf(BuildContext context) {
  final box = context.findRenderObject()! as RenderBox;
  return box.localToGlobal(Offset.zero) & box.size;
}

/// A title as a safe file name.
String fileName(String title) {
  final name = title
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  final short = String.fromCharCodes(name.runes.take(40));
  return short.isEmpty ? 'code' : short;
}

/// Photos in and pictures out, through the windows of the phone.
class Pictures {
  const Pictures();

  /// The bytes of a chosen photo, or null.
  Future<Uint8List?> pick() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      requestFullMetadata: false,
    );
    return file?.readAsBytes();
  }

  /// Null when saved, else what went wrong in plain words.
  Future<String?> save(Uint8List png, String name) async {
    try {
      if (!await Gal.requestPermission()) return _notAllowed;
      await Gal.putImageBytes(png, name: name);
      return null;
    } on GalException catch (e) {
      return switch (e.type) {
        GalExceptionType.permissionDenied => _notAllowed,
        GalExceptionType.notEnoughSpace => 'This phone is full.',
        _ => 'The picture could not be saved.',
      };
    }
  }

  static const _notAllowed =
      'Photos is off for this app. You can allow it in the iPhone Settings.';

  /// Opens the share window with one PNG for each name. [make] is called for
  /// one picture after the other, so that a thousand don't fill the memory.
  Future<void> share(
    List<String> names,
    Future<Uint8List> Function(int) make,
    Rect origin,
  ) async {
    final base = await getTemporaryDirectory();
    final folder = await Directory('${base.path}/share').create();
    // Left over from last time.
    await for (final old in folder.list()) {
      await old.delete(recursive: true);
    }
    final files = <XFile>[];
    for (final (i, name) in names.indexed) {
      final file = File('${folder.path}/$name.png');
      await file.writeAsBytes(await make(i));
      files.add(XFile(file.path, mimeType: 'image/png'));
    }
    await SharePlus.instance.share(
      ShareParams(files: files, sharePositionOrigin: origin),
    );
  }

  Future<void> shareText(String text, Rect origin) => SharePlus.instance.share(
    ShareParams(text: text, sharePositionOrigin: origin),
  );
}

/// Copies and says so.
Future<void> copyText(String text) =>
    Clipboard.setData(ClipboardData(text: text));
