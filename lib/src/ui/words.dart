import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../core/bytes.dart';
import '../data/issuer.dart';

/// "Dec 25, 2026"
String dayOf(BuildContext context, DateTime time) =>
    MaterialLocalizations.of(context).formatShortDate(time.toLocal());

/// "Dec 25, 2026 at 9:41 AM"
String momentOf(BuildContext context, DateTime time) {
  final clock = TimeOfDay.fromDateTime(time.toLocal()).format(context);
  return '${dayOf(context, time)} at $clock';
}

/// The key id in groups that two people can read to each other.
String fingerprint(Uint8List keyId) {
  final hex = [for (final b in keyId) b.toRadixString(16).padLeft(2, '0')]
      .join()
      .toUpperCase();
  return [for (var i = 0; i < hex.length; i += 4) hex.substring(i, i + 4)]
      .join(' ');
}

/// Someone on the list with this name but another key.
Issuer? sameNameOtherKey(List<Issuer> issuers, String name, Uint8List keyId) {
  String plain(String s) => s.toLowerCase().replaceAll(RegExp(r'\s+'), '');
  return issuers
      .where((i) => plain(i.name) == plain(name) && !sameBytes(i.keyId, keyId))
      .firstOrNull;
}

/// Names and titles have one byte for their length in a code.
String? nameProblem(String name) => name == ''
    ? 'Please write a name.'
    : utf8.encode(name).length > 120
    ? 'Please use a shorter name.'
    : null;

String countOf(int n, String one, String many) =>
    n == 1 ? '1 $one' : '${withCommas(n)} $many';

String withCommas(int n) =>
    '$n'.replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');

const signedWith = 'a published standard designed to resist quantum computers';
