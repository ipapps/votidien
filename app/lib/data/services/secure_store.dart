import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const _keptKey = 'kept_on_this_phone';
const _kept = 'yes';

/// The encrypted storage of the phone. It holds the session and the choice of
/// the day, which is an opinion and stays out of plain preferences.
class SecureStore {
  SecureStore({required this._storage});

  /// The keychain of this phone only: out of the backups, and out of a new
  /// phone set up from this one. Readable once the phone was unlocked once.
  SecureStore.ofThisPhone()
    : _storage = const FlutterSecureStorage(
        iOptions: IOSOptions(
          accessibility: KeychainAccessibility.first_unlock_this_device,
        ),
      );

  final FlutterSecureStorage _storage;

  /// Every use waits for the values written before to move to this phone.
  late final Future<void> _ready = _keepOnThisPhone();

  /// Writes again, once, each value written before under the access of the
  /// first versions, which went into the backups. A failure leaves them
  /// readable where they are, until the next start.
  Future<void> _keepOnThisPhone() async {
    try {
      if (await _storage.read(key: _keptKey) == _kept) return;
      final values = await _storage.readAll();
      for (final MapEntry(:key, :value) in values.entries) {
        await _storage.write(key: key, value: value);
      }
      await _storage.write(key: _keptKey, value: _kept);
    } on Exception {
      return;
    }
  }

  Future<String?> read(String key) async {
    await _ready;
    return _storage.read(key: key);
  }

  Future<void> write(String key, String value) async {
    await _ready;
    return _storage.write(key: key, value: value);
  }

  Future<void> delete(String key) async {
    await _ready;
    return _storage.delete(key: key);
  }
}
