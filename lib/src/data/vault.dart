import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/bytes.dart';
import '../core/envelope.dart';
import '../core/envelope_codec.dart';
import '../core/ml_dsa.dart';
import '../core/signer.dart';
import '../core/verifier.dart';
import 'issuer.dart';
import 'json_file.dart';
import 'secret_store.dart';

/// The secret key isn't on this phone, for example after moving to a new one.
/// [Vault.createMe] then makes a new key; the old one stays known as an issuer.
class KeyLostException implements Exception {
  const KeyLostException();

  @override
  String toString() => 'The secret key is not on this phone';
}

/// The signature of an identity or batch code is wrong, or its maker isn't
/// saved, so it can't be stored.
class NotGenuineException implements Exception {
  const NotGenuineException();

  @override
  String toString() => 'This code is not genuine';
}

/// A code that was made on this phone.
class MadeCode {
  MadeCode({
    String? id,
    required this.title,
    required this.madeAt,
    this.envelopes = const [],
    this.isColor = false,
    this.plainText,
  }) : id = id ?? hexOf(secureRandomBytes(8));

  final String id;
  final String title;
  final DateTime madeAt;

  /// Empty for an ordinary QR code.
  final List<Uint8List> envelopes;
  final bool isColor;

  /// The text of an ordinary QR code.
  final String? plainText;

  // Kept, because a large batch takes a while to encode.
  late final Map<String, Object?> _json = {
    'id': id,
    'title': title,
    'madeAt': madeAt.millisecondsSinceEpoch,
    'envelopes': [for (final envelope in envelopes) base64Encode(envelope)],
    'isColor': isColor,
    'plainText': plainText,
  };
}

/// Everything the app remembers. The secret key is only in the [SecretStore];
/// the rest is in two JSON files in one folder.
class Vault extends ChangeNotifier implements Trust {
  Vault._(Directory folder, this._secrets)
    : _file = JsonFile(folder, 'vault.json'),
      _madeFile = JsonFile(folder, 'made.json');

  static const maxScans = 5000;
  static const _secretName = 'me';
  static const _fileVersion = 1;

  final SecretStore _secrets;
  final JsonFile _file;
  final JsonFile _madeFile;

  Issuer? _me;
  final Map<String, Issuer> _issuers = {};
  final Map<String, BatchSignatureEnvelope> _batches = {};
  final Map<String, int> _scans = {};
  final Map<String, MadeCode> _made = {};
  Future<void> _lastKeyWork = Future.value();

  static Future<Vault> open({
    required Directory folder,
    required SecretStore secrets,
  }) async {
    await folder.create(recursive: true);
    final vault = Vault._(folder, secrets);
    await vault._load();
    return vault;
  }

  // Me

  Issuer? get me => _me;

  /// Makes my key. If a key from an earlier installation is still on the phone,
  /// that one is used again, with the new [name].
  Future<void> createMe(String name, SignatureAlgorithm algorithm) =>
      _oneByOne(() async {
        final saved = _Secret.parse(await _secrets.read(_secretName));
        final old = _me;
        if (old != null && saved != null && saved.isKeyOf(old)) {
          throw StateError('There is a key already');
        }
        final secret = old == null && saved != null
            ? saved.renamed(name)
            : _Secret(
                algorithm: algorithm,
                name: name,
                addedAt: _now(),
                seed: secureRandomBytes(seedBytes),
              );
        // First the key. If the phone stops here, opening restores the rest.
        await _secrets.write(_secretName, secret.toText());
        if (old != null) {
          // Its codes stay genuine.
          _issuers[hexOf(old.keyId)] = Issuer(
            algorithm: old.algorithm,
            publicKey: old.publicKey,
            name: old.name,
            addedAt: old.addedAt,
          );
        }
        _setMe(secret.toIssuer());
        await _save();
      });

  Future<void> renameMe(String name) => _oneByOne(() async {
    final me = _me;
    if (me == null) throw StateError('There is no key yet');
    final secret = _Secret.parse(await _secrets.read(_secretName));
    if (secret != null && secret.isKeyOf(me)) {
      await _secrets.write(_secretName, secret.renamed(name).toText());
    }
    _setMe(
      Issuer(
        algorithm: me.algorithm,
        publicKey: me.publicKey,
        name: name,
        addedAt: me.addedAt,
        isMe: true,
      ),
    );
    await _save();
  });

  /// Throws [KeyLostException] if the secret key isn't on this phone.
  Future<Signer> signer() => _oneByOne(() async {
    final me = _me;
    if (me == null) throw StateError('There is no key yet');
    final secret = _Secret.parse(await _secrets.read(_secretName));
    if (secret == null) throw const KeyLostException();
    final signer = secret.toSigner();
    if (!sameBytes(signer.keyId, me.keyId)) throw const KeyLostException();
    return signer;
  });

  void _setMe(Issuer me) {
    _me = me;
    _issuers.remove(hexOf(me.keyId));
  }

  // Others

  /// The saved issuers, without [me].
  List<Issuer> get issuers => List.unmodifiable(_issuers.values);

  @override
  Issuer? issuer(Uint8List keyId) {
    final me = _me;
    if (me != null && sameBytes(me.keyId, keyId)) return me;
    return _issuers[hexOf(keyId)];
  }

  /// Saves the maker of an identity code, or gives a saved one a new name.
  /// Throws [NotGenuineException] if the signature is wrong.
  Future<void> trust(IdentityEnvelope identity, {String? name}) async {
    if (!verifyIdentity(identity)) throw const NotGenuineException();
    final keyId = keyIdOf(identity.algorithm, identity.publicKey);
    final known = issuer(keyId);
    if (known != null && known.isMe) return;
    _issuers[hexOf(keyId)] = Issuer(
      algorithm: identity.algorithm,
      publicKey: identity.publicKey,
      name: name ?? identity.name,
      addedAt: known?.addedAt ?? _now(),
    );
    await _save();
  }

  /// Also removes the batches of this issuer.
  Future<void> forget(Issuer issuer) async {
    if (_issuers.remove(hexOf(issuer.keyId)) == null) return;
    _batches.removeWhere((_, batch) => sameBytes(batch.keyId, issuer.keyId));
    await _save();
  }

  // Batches

  List<BatchSignatureEnvelope> get batches =>
      List.unmodifiable(_batches.values);

  @override
  BatchSignatureEnvelope? batch(Uint8List keyId, Uint8List batchId) =>
      _batches[_batchKey(keyId, batchId)];

  /// Throws [NotGenuineException] if the signature is wrong or its maker isn't
  /// saved.
  Future<void> addBatch(BatchSignatureEnvelope batch) async {
    if (!_isGenuine(batch)) throw const NotGenuineException();
    _batches[_batchKey(batch.keyId, batch.batchId)] = batch;
    await _save();
  }

  Future<void> removeBatch(BatchSignatureEnvelope batch) async {
    _batches.remove(_batchKey(batch.keyId, batch.batchId));
    await _save();
  }

  bool _isGenuine(BatchSignatureEnvelope batch) =>
      check(batch, trust: this, now: _now()).status == .batchSignature;

  static String _batchKey(Uint8List keyId, Uint8List batchId) =>
      '${hexOf(keyId)}/${hexOf(batchId)}';

  // Scans

  /// When this code was first scanned here, or null.
  DateTime? firstScan(Uint8List codeHash) {
    final time = _scans[base64Encode(codeHash)];
    return time == null ? null : _toTime(time);
  }

  /// Remembers the first scan only. Above [maxScans] the oldest are forgotten.
  Future<void> markScanned(Uint8List codeHash, DateTime time) async {
    final key = base64Encode(codeHash);
    if (_scans.containsKey(key)) return;
    _scans[key] = time.millisecondsSinceEpoch;
    while (_scans.length > maxScans) {
      _scans.remove(_scans.keys.first);
    }
    await _save();
  }

  Future<void> clearScans() async {
    _scans.clear();
    await _save();
  }

  // Made codes

  /// The newest first.
  List<MadeCode> get made => List.unmodifiable(_made.values.toList().reversed);

  Future<void> addMade(MadeCode code) async {
    _made[code.id] = code;
    await _saveMade();
  }

  Future<void> removeMade(MadeCode code) async {
    _made.remove(code.id);
    await _saveMade();
  }

  /// Also erases the secret key. This can't be undone.
  Future<void> eraseAll() => _oneByOne(() async {
    // First the key: otherwise it would come back at the next start.
    await _secrets.delete(_secretName);
    _me = null;
    _issuers.clear();
    _batches.clear();
    _scans.clear();
    _made.clear();
    await Future.wait([_save(), _saveMade()]);
    await _file.deleteCopies();
    await _madeFile.deleteCopies();
  });

  // Files

  Future<void> _save() {
    notifyListeners();
    return _file.write(
      () => {
        'version': _fileVersion,
        'me': _me == null ? null : _issuerToJson(_me!),
        'issuers': [
          for (final issuer in _issuers.values) _issuerToJson(issuer),
        ],
        'batches': [
          for (final batch in _batches.values)
            base64Encode(encodeEnvelope(batch)),
        ],
        'scans': [
          for (final MapEntry(:key, :value) in _scans.entries) [key, value],
        ],
      },
    );
  }

  Future<void> _saveMade() {
    notifyListeners();
    return _madeFile.write(
      () => {
        'version': _fileVersion,
        'made': [for (final code in _made.values) code._json],
      },
    );
  }

  Future<void> _load() async {
    final json = await _file.read();
    if (json != null) {
      final isComplete = _readVault(json);
      if (!isComplete) {
        await _file.keepCopy();
        await _save();
      }
    }
    final madeJson = await _madeFile.read();
    if (madeJson != null) {
      final isComplete = _readEach(madeJson, 'made', (Object? item) {
        final code = _madeFromJson(item as Map<String, dynamic>);
        _made[code.id] = code;
      });
      if (!isComplete) {
        await _madeFile.keepCopy();
        await _saveMade();
      }
    }
    if (_me == null) await _restoreMe();
  }

  /// Reads what it can. False if something was left out.
  bool _readVault(Map<String, dynamic> json) {
    var isComplete = true;
    if (json['me'] != null) {
      isComplete &= _attempt(
        () => _me = _issuerFromJson(json['me'], isMe: true),
      );
    }
    isComplete &= _readEach(json, 'issuers', (item) {
      final issuer = _issuerFromJson(item);
      if (issuer != _me) _issuers[hexOf(issuer.keyId)] = issuer;
    });
    isComplete &= _readEach(json, 'batches', (item) {
      final batch = decodeEnvelope(base64Decode(item as String));
      // The file is not proof. Check the signature again.
      if (batch is! BatchSignatureEnvelope || !_isGenuine(batch)) {
        throw const FormatException('Wrong batch');
      }
      _batches[_batchKey(batch.keyId, batch.batchId)] = batch;
    });
    isComplete &= _readEach(json, 'scans', (item) {
      final [String hash, int time] = item as List<dynamic>;
      _scans[hash] = _toTime(time).millisecondsSinceEpoch;
    });
    return isComplete;
  }

  bool _readEach(
    Map<String, dynamic> json,
    String name,
    void Function(Object? item) read,
  ) {
    final items = json[name];
    if (json['version'] != _fileVersion || items is! List) return false;
    var isComplete = true;
    for (final item in items) {
      isComplete &= _attempt(() => read(item));
    }
    return isComplete;
  }

  /// The Keychain of an iPhone outlives the app. After a new installation, or
  /// if the file was lost, the same key is used again.
  Future<void> _restoreMe() async {
    final _Secret? secret;
    try {
      secret = _Secret.parse(await _secrets.read(_secretName));
    } on Exception {
      // Checking codes works without it, and createMe looks again.
      return;
    }
    if (secret == null) return;
    _setMe(secret.toIssuer());
    await _save();
  }

  /// Work on the secret key, one after the other.
  Future<T> _oneByOne<T>(Future<T> Function() work) {
    final result = _lastKeyWork.then((_) => work());
    _lastKeyWork = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }
}

/// What is in the [SecretStore]: the seed of the key, and enough to use it
/// again if the file is gone.
class _Secret {
  const _Secret({
    required this.algorithm,
    required this.name,
    required this.addedAt,
    required this.seed,
  });
  final SignatureAlgorithm algorithm;
  final String name;
  final DateTime addedAt;
  final Uint8List seed;

  /// Null if there is no usable secret in [text].
  static _Secret? parse(String? text) {
    if (text == null) return null;
    _Secret? secret;
    _attempt(() {
      final json = jsonDecode(text) as Map<String, dynamic>;
      final seed = base64Decode(json['seed'] as String);
      if (seed.length != seedBytes) throw const FormatException('Wrong seed');
      secret = _Secret(
        algorithm: _algorithmFromJson(json['algorithm']),
        name: json['name'] as String,
        addedAt: _toTime(json['addedAt'] as int),
        seed: seed,
      );
    });
    return secret;
  }

  String toText() => jsonEncode({
    'algorithm': algorithm.id,
    'name': name,
    'addedAt': addedAt.millisecondsSinceEpoch,
    'seed': base64Encode(seed),
  });

  _Secret renamed(String name) =>
      _Secret(algorithm: algorithm, name: name, addedAt: addedAt, seed: seed);

  Signer toSigner() => Signer(algorithm: algorithm, seed: seed);

  Issuer toIssuer() => Issuer(
    algorithm: algorithm,
    publicKey: toSigner().publicKey,
    name: name,
    addedAt: addedAt,
    isMe: true,
  );

  bool isKeyOf(Issuer issuer) => sameBytes(toSigner().keyId, issuer.keyId);
}

/// False if [read] fails on damaged data: a wrong type, length or value.
bool _attempt(void Function() read) {
  try {
    read();
    return true;
  } on FormatException {
    return false;
  } on TypeError {
    return false;
  } on StateError {
    return false;
  } on ArgumentError {
    return false;
  }
}

Map<String, Object?> _issuerToJson(Issuer issuer) => {
  'algorithm': issuer.algorithm.id,
  'publicKey': base64Encode(issuer.publicKey),
  'name': issuer.name,
  'addedAt': issuer.addedAt.millisecondsSinceEpoch,
};

Issuer _issuerFromJson(Object? item, {bool isMe = false}) {
  final json = item as Map<String, dynamic>;
  return Issuer(
    algorithm: _algorithmFromJson(json['algorithm']),
    publicKey: base64Decode(json['publicKey'] as String),
    name: json['name'] as String,
    addedAt: _toTime(json['addedAt'] as int),
    isMe: isMe,
  );
}

MadeCode _madeFromJson(Map<String, dynamic> json) => MadeCode(
  id: json['id'] as String,
  title: json['title'] as String,
  madeAt: _toTime(json['madeAt'] as int),
  envelopes: [
    for (final envelope in json['envelopes'] as List<dynamic>)
      base64Decode(envelope as String),
  ],
  isColor: json['isColor'] as bool,
  plainText: json['plainText'] as String?,
);

SignatureAlgorithm _algorithmFromJson(Object? id) =>
    SignatureAlgorithm.values.firstWhere((algorithm) => algorithm.id == id);

DateTime _now() => DateTime.now().toUtc();

DateTime _toTime(int milliseconds) =>
    DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: true);
