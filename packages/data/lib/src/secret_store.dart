import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Secret variable values: Keychain on iOS, Keystore-backed on Android.
abstract interface class SecretStore {
  Future<void> write(String id, String value);
  Future<void> delete(String id);
  Future<Map<String, String>> readAll(List<String> ids);
}

final class SecureSecretStore implements SecretStore {
  SecureSecretStore([FlutterSecureStorage? storage])
    : _s =
          storage ??
          const FlutterSecureStorage(
            iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
          );

  final FlutterSecureStorage _s;
  final Map<String, String> _cache = {};

  static String _k(String id) => 'var.$id';

  @override
  Future<void> write(String id, String value) async {
    _cache[id] = value;
    await _s.write(key: _k(id), value: value);
  }

  @override
  Future<void> delete(String id) async {
    if (_cache.remove(id) == null) {
      // may still be persisted from an earlier session
    }
    await _s.delete(key: _k(id));
  }

  @override
  Future<Map<String, String>> readAll(List<String> ids) async {
    final out = <String, String>{};
    for (final id in ids) {
      final cached = _cache[id];
      if (cached != null) {
        out[id] = cached;
        continue;
      }
      final v = await _s.read(key: _k(id));
      if (v != null) {
        _cache[id] = v;
        out[id] = v;
      }
    }
    return out;
  }
}

/// For tests.
final class MemorySecretStore implements SecretStore {
  final Map<String, String> values = {};
  @override
  Future<void> write(String id, String value) async => values[id] = value;
  @override
  Future<void> delete(String id) async => values.remove(id);
  @override
  Future<Map<String, String>> readAll(List<String> ids) async => {
    for (final id in ids)
      if (values[id] != null) id: values[id]!,
  };
}
