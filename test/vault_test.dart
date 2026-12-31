import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:color_qr/src/core/bytes.dart';
import 'package:color_qr/src/core/envelope.dart';
import 'package:color_qr/src/core/envelope_codec.dart';
import 'package:color_qr/src/core/signer.dart';
import 'package:color_qr/src/core/verifier.dart';
import 'package:color_qr/src/data/issuer.dart';
import 'package:color_qr/src/data/secret_store.dart';
import 'package:color_qr/src/data/vault.dart';
import 'package:flutter_test/flutter_test.dart';

/// A Keychain that can't be read, as on a locked phone.
class LockedStore extends MemoryStore {
  bool isLocked = true;

  @override
  Future<String?> read(String key) async =>
      isLocked ? throw Exception('Locked') : super.read(key);
}

final now = DateTime.utc(2027, 6);
final claims = Claims(title: 'A', content: 'B', issuedAt: DateTime.utc(2027));

void main() {
  late Directory folder;
  late MemoryStore secrets;
  late Vault vault;
  final other = Signer(algorithm: .mlDsa65, seed: Uint8List(32));

  Future<Vault> open() => Vault.open(folder: folder, secrets: secrets);
  File file(String name) => File('${folder.path}/$name');
  Iterable<FileSystemEntity> copies() =>
      folder.listSync().where((entry) => entry.path.contains('.broken-'));

  setUp(() async {
    folder = Directory.systemTemp.createTempSync('vault_test');
    secrets = MemoryStore();
    vault = await open();
  });
  tearDown(() => folder.deleteSync(recursive: true));

  test('my key stays the same after opening again', () async {
    expect(vault.me, isNull);
    await expectLater(vault.signer(), throwsStateError);
    await vault.createMe('Neehar', .mlDsa65);
    final me = vault.me!;
    expect(
      (me.name, me.isMe, me.algorithm),
      ('Neehar', true, SignatureAlgorithm.mlDsa65),
    );

    vault = await open();
    expect(vault.me, me);
    expect(vault.issuers, isEmpty);
    final code = (await vault.signer()).sign(claims);
    final result = check(code, trust: vault, now: now);
    expect(result.status, CheckStatus.genuine);
    expect(result.issuer!.isMe, isTrue);
    await expectLater(vault.createMe('Again', .mlDsa44), throwsStateError);
  });

  test('two taps make one key', () async {
    final first = vault.createMe('A', .mlDsa44);
    await expectLater(vault.createMe('B', .mlDsa44), throwsStateError);
    await first;
    expect((await vault.signer()).keyId, vault.me!.keyId);
  });

  test('the seed is not in the files', () async {
    await vault.createMe('Neehar', .mlDsa44);
    await vault.addMade(MadeCode(title: 'A', madeAt: now));
    final seed = jsonDecode(secrets.values.values.single)['seed'] as String;
    expect(base64Decode(seed).length, 32);
    for (final entry in folder.listSync()) {
      final text = (entry as File).readAsStringSync();
      expect(text, isNot(contains(seed)));
      expect(text, isNot(contains(hexOf(base64Decode(seed)))));
      expect(text, isNot(contains('seed')));
    }
  });

  test('after a new installation the same key is used again', () async {
    await vault.createMe('Old name', .mlDsa65);
    await vault.renameMe('New name');
    final me = vault.me!;
    file('vault.json').deleteSync();

    vault = await open();
    expect(vault.me, me);
    expect(vault.me!.name, 'New name');
    expect((await vault.signer()).keyId, me.keyId);
  });

  test('a Keychain that was locked at the start loses no key', () async {
    await vault.createMe('Neehar', .mlDsa65);
    final me = vault.me!;
    file('vault.json').deleteSync();
    final locked = LockedStore()..values.addAll(secrets.values);
    vault = await Vault.open(folder: folder, secrets: locked);
    expect(vault.me, isNull);
    await expectLater(vault.createMe('Me', .mlDsa44), throwsException);
    locked.isLocked = false;
    await vault.createMe('Me', .mlDsa44);
    expect(vault.me, me);
    expect(vault.me!.name, 'Me');
  });

  test('a lost key is reported, and can be replaced', () async {
    await vault.createMe('Neehar', .mlDsa44);
    final code = (await vault.signer()).sign(claims);
    final old = vault.me!;
    for (final bad in [null, 'nonsense', '{}', '{"seed":"AAAA"}']) {
      secrets.values.clear();
      if (bad != null) secrets.values['me'] = bad;
      vault = await open();
      expect(vault.me, old);
      await expectLater(vault.signer(), throwsA(isA<KeyLostException>()));
    }

    await vault.createMe('Neehar', .mlDsa44);
    expect(vault.me, isNot(old));
    expect((await vault.signer()).keyId, vault.me!.keyId);
    expect(vault.issuers, [old]);
    expect(check(code, trust: vault, now: now).status, CheckStatus.genuine);
  });

  test('issuers are saved, renamed and forgotten', () async {
    await vault.trust(other.identity('Shop'));
    await vault.trust(other.identity('Shop'), name: 'My shop');
    vault = await open();
    expect(vault.issuers.single.name, 'My shop');
    final code = other.sign(claims);
    expect(check(code, trust: vault, now: now).status, CheckStatus.genuine);

    final batch = other.signBatch('Day 1', [claims]);
    await vault.addBatch(batch.signature);
    await vault.forget(vault.issuers.single);
    vault = await open();
    expect(vault.issuers, isEmpty);
    expect(vault.batches, isEmpty);
    expect(
      check(code, trust: vault, now: now).status,
      CheckStatus.unknownIssuer,
    );
  });

  test('my own identity code does not make a second issuer', () async {
    await vault.createMe('Neehar', .mlDsa44);
    await vault.trust((await vault.signer()).identity('Fake name'));
    expect(vault.issuers, isEmpty);
    expect(vault.me!.name, 'Neehar');
  });

  test('a wrong identity or batch is not saved', () async {
    final identity = other.identity('Shop');
    final wrong = IdentityEnvelope(
      algorithm: identity.algorithm,
      publicKey: identity.publicKey,
      name: 'Bank',
      signature: identity.signature,
    );
    final throwsNotGenuine = throwsA(isA<NotGenuineException>());
    await expectLater(vault.trust(wrong), throwsNotGenuine);
    final batch = other.signBatch('Day 1', [claims]).signature;
    await expectLater(vault.addBatch(batch), throwsNotGenuine);
    expect(vault.issuers, isEmpty);
    expect(vault.batches, isEmpty);
  });

  test('batches are checked again when opening', () async {
    await vault.trust(other.identity('Shop'));
    final batch = other.signBatch('Day 1', [claims, claims]);
    await vault.addBatch(batch.signature);
    vault = await open();
    expect(vault.batches.single.name, 'Day 1');
    expect(
      check(batch.items[1], trust: vault, now: now).status,
      CheckStatus.genuine,
    );

    final json = jsonDecode(file('vault.json').readAsStringSync());
    final bytes = encodeEnvelope(batch.signature);
    bytes[50] ^= 1;
    json['batches'] = [base64Encode(bytes)];
    file('vault.json').writeAsStringSync(jsonEncode(json));
    vault = await open();
    expect(vault.batches, isEmpty);
    expect(vault.issuers.length, 1);
    expect(copies().length, 1);
    // Only one copy, not one at each start.
    await open();
    expect(copies().length, 1);

    await vault.addBatch(batch.signature);
    await vault.removeBatch(batch.signature);
    expect(vault.batches, isEmpty);
  });

  test('scans remember the first time, up to a limit', () async {
    Uint8List hash(int i) => sha256Of([i & 255, i >> 8]);
    expect(vault.firstScan(hash(0)), isNull);
    final writes = [
      for (var i = 0; i <= Vault.maxScans; i++)
        vault.markScanned(hash(i), now.add(Duration(seconds: i))),
    ];
    await Future.wait(writes);
    await vault.markScanned(hash(1), DateTime.utc(2030));
    vault = await open();
    expect(vault.firstScan(hash(0)), isNull);
    expect(vault.firstScan(hash(1)), now.add(const Duration(seconds: 1)));
    await vault.clearScans();
    expect(vault.firstScan(hash(1)), isNull);
  });

  test('made codes, the newest first', () async {
    final first = MadeCode(
      title: 'Signed',
      madeAt: now,
      envelopes: [encodeEnvelope(other.sign(claims))],
      isColor: true,
    );
    await vault.addMade(first);
    await vault.addMade(MadeCode(title: 'Plain', madeAt: now, plainText: 'Hi'));
    vault = await open();
    expect([for (final code in vault.made) code.title], ['Plain', 'Signed']);
    expect(vault.made.first.plainText, 'Hi');
    expect(vault.made.last.id, first.id);
    expect(vault.made.last.madeAt, now);
    expect(vault.made.last.isColor, isTrue);
    expect(vault.made.last.envelopes, first.envelopes);
    await vault.removeMade(first);
    expect((await open()).made.single.title, 'Plain');
  });

  test('files that make no sense are put aside, not overwritten', () async {
    final bad = <List<int>>[
      utf8.encode('{"version":1,"me":'),
      utf8.encode('[1, 2]'),
      [0xff, 0xfe, 0],
      [],
    ];
    for (final (index, bytes) in bad.indexed) {
      file('vault.json').writeAsBytesSync(bytes);
      vault = await open();
      expect(vault.issuers, isEmpty);
      expect(copies().length, index + 1);
      expect(
        copies().any(
          (copy) => sameBytes((copy as File).readAsBytesSync(), bytes),
        ),
        isTrue,
      );
    }
  });

  test('wrong values inside the files never stop the app', () async {
    await vault.createMe('Neehar', .mlDsa44);
    await vault.trust(other.identity('Shop'));
    final good = file('vault.json').readAsStringSync();
    const wrongs = [null, 1, 'x', <Object>[], <String, Object>{}, 1e300];
    for (final name in ['version', 'me', 'issuers', 'batches', 'scans']) {
      for (final wrong in wrongs) {
        final json = jsonDecode(good) as Map<String, dynamic>;
        for (final value in [
          wrong,
          [wrong],
          [
            [wrong, wrong],
          ],
        ]) {
          json[name] = value;
          file('vault.json').writeAsStringSync(jsonEncode(json));
          vault = await open();
          // The key is restored from the secret store if need be.
          expect(vault.me!.name, 'Neehar', reason: '$name: $value');
        }
      }
    }
  });

  test('many changes at once end up in the file', () async {
    final signers = [
      for (var i = 0; i < 20; i++)
        Signer(algorithm: .mlDsa44, seed: Uint8List(32)..[0] = i),
    ];
    var notified = 0;
    vault.addListener(() => notified++);
    await Future.wait([
      for (final signer in signers) vault.trust(signer.identity('x')),
    ]);
    expect(notified, 20);
    expect((await open()).issuers.length, 20);
    expect(file('vault.json.tmp').existsSync(), isFalse);
  });

  test('a failed write is reported and the next one works', () async {
    final blocker = Directory('${folder.path}/vault.json.tmp')..createSync();
    await expectLater(
      vault.trust(other.identity('Shop')),
      throwsA(isA<FileSystemException>()),
    );
    blocker.deleteSync();
    await vault.markScanned(Uint8List(32), now);
    expect((await open()).issuers.single.name, 'Shop');
  });

  test('erasing leaves nothing', () async {
    file('vault.json').writeAsStringSync('broken');
    vault = await open();
    await vault.createMe('Neehar', .mlDsa44);
    await vault.trust(other.identity('Shop'));
    await vault.markScanned(Uint8List(32), now);
    await vault.addMade(MadeCode(title: 'Secret plan', madeAt: now));
    await vault.eraseAll();
    expect(secrets.values, isEmpty);
    expect(copies(), isEmpty);
    vault = await open();
    expect(vault.me, isNull);
    expect(vault.issuers, isEmpty);
    expect(vault.made, isEmpty);
    expect(vault.firstScan(Uint8List(32)), isNull);
  });

  test('issuers with the same key are the same', () {
    Issuer named(String name) => Issuer(
      algorithm: other.algorithm,
      publicKey: other.publicKey,
      name: name,
      addedAt: now,
    );
    expect(named('A'), named('B'));
    expect({named('A'), named('B')}.length, 1);
  });
}
