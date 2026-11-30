import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// The encrypted storage of the phone. It holds the session and the choice of
/// the day, which is an opinion and stays out of plain preferences.
class SecureStore {
  SecureStore({required this._storage});

  final FlutterSecureStorage _storage;

  Future<String?> read(String key) => _storage.read(key: key);

  Future<void> write(String key, String value) {
    return _storage.write(key: key, value: value);
  }

  Future<void> delete(String key) => _storage.delete(key: key);
}
