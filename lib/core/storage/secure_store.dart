import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Tokens and private keys, in the phone's Keystore or Keychain.
abstract interface class SecureStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);

  /// Every entry whose key starts with [prefix].
  Future<Map<String, String>> readAll(String prefix);

  /// Removes every entry whose key starts with [prefix]. An empty prefix removes everything.
  Future<void> deleteAll(String prefix);
}

class DeviceSecureStore implements SecureStore {
  const DeviceSecureStore();
  static const _s = FlutterSecureStorage(
    // Stays on this phone: not in iCloud Keychain, and not in a backup restored elsewhere.
    iOptions: IOSOptions(accessibility: KeychainAccessibility.unlocked_this_device),
  );

  @override
  Future<String?> read(String key) => _s.read(key: key);
  @override
  Future<void> write(String key, String value) => _s.write(key: key, value: value);
  @override
  Future<void> delete(String key) => _s.delete(key: key);
  @override
  Future<Map<String, String>> readAll(String prefix) async =>
      {...await _s.readAll()}..removeWhere((k, _) => !k.startsWith(prefix));
  @override
  Future<void> deleteAll(String prefix) async {
    if (prefix.isEmpty) return _s.deleteAll();
    for (final key in (await readAll(prefix)).keys) {
      await _s.delete(key: key);
    }
  }
}

/// For tests.
class MemorySecureStore implements SecureStore {
  final Map<String, String> values = {};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
  @override
  Future<void> delete(String key) async => values.remove(key);
  @override
  Future<Map<String, String>> readAll(String prefix) async => {...values}..removeWhere((k, _) => !k.startsWith(prefix));
  @override
  Future<void> deleteAll(String prefix) async => values.removeWhere((k, _) => k.startsWith(prefix));
}

final secureStoreProvider = Provider<SecureStore>((_) => const DeviceSecureStore());
