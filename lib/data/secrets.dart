import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Where API keys live. The app uses [SecureSecretStore] (Android Keystore-backed EncryptedSharedPreferences / iOS
/// Keychain); tests and tools use [MemorySecretStore]. Keys used to sit in plain SharedPreferences, readable from a
/// backup or a rooted phone; SettingsController moves any left there into the store on first launch.
abstract class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);

  /// Reads every key in [keys] (missing keys are left out).
  Future<Map<String, String>> readAll(Iterable<String> keys) async {
    final out = <String, String>{};
    for (final k in keys) {
      final v = await read(k);
      if (v != null) out[k] = v;
    }
    return out;
  }
}

class SecureSecretStore extends SecretStore {
  SecureSecretStore([FlutterSecureStorage? storage])
      : _s = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
              iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
            );
  final FlutterSecureStorage _s;

  static const _prefix = 'kcalora.';

  @override
  Future<String?> read(String key) => _s.read(key: '$_prefix$key');
  @override
  Future<void> write(String key, String value) =>
      value.isEmpty ? _s.delete(key: '$_prefix$key') : _s.write(key: '$_prefix$key', value: value);
  @override
  Future<void> delete(String key) => _s.delete(key: '$_prefix$key');
}

class MemorySecretStore extends SecretStore {
  MemorySecretStore([Map<String, String>? initial]) : values = {...?initial};
  final Map<String, String> values;
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async {
    if (value.isEmpty) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }
  @override
  Future<void> delete(String key) async => values.remove(key);
}
