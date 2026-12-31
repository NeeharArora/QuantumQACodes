import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// A small, protected place for secrets.
abstract class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// The Keychain (iPhone) or Keystore (Android). On iPhone a secret can only be
/// read while the phone is unlocked, and it never leaves the phone: it isn't
/// synchronized and a backup can't be restored on another device.
class KeychainStore implements SecretStore {
  const KeychainStore();

  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accountName: 'color_qr',
      accessibility: KeychainAccessibility.unlocked_this_device,
      synchronizable: false,
    ),
    mOptions: MacOsOptions(
      accountName: 'color_qr',
      accessibility: KeychainAccessibility.unlocked_this_device,
      synchronizable: false,
    ),
  );

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Forgets everything when the app stops. For tests.
class MemoryStore implements SecretStore {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}
