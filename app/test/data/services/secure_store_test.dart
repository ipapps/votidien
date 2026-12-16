import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/data/services/secure_store.dart';

class MockStorage extends Mock implements FlutterSecureStorage {}

/// The keychain of the phone, in memory, behind the channel of the plugin.
/// It keeps each write it was asked, with its options.
class Keychain {
  final data = <String, String>{};
  final writes = <(String, String, Map<Object?, Object?>)>[];
  bool failsToList = false;

  Future<Object?> answer(MethodCall call) async {
    final arguments = call.arguments as Map<Object?, Object?>;
    final key = arguments['key'] as String?;
    switch (call.method) {
      case 'readAll':
        if (failsToList) throw PlatformException(code: 'locked');
        return Map.of(data);
      case 'write':
        final value = arguments['value']! as String;
        writes.add((key!, value, arguments['options']! as Map));
        data[key] = value;
      case 'delete':
        data.remove(key);
      default:
        return data[key];
    }
    return null;
  }
}

void main() {
  group('with the storage given', () {
    late MockStorage storage;
    late SecureStore store;

    setUp(() {
      storage = MockStorage();
      store = SecureStore(storage: storage);
      when(
        () => storage.read(key: 'kept_on_this_phone'),
      ).thenAnswer((_) async => 'yes');
    });

    test('reads a value', () async {
      when(() => storage.read(key: 'k')).thenAnswer((_) async => 'v');

      expect(await store.read('k'), 'v');
    });

    test('writes a value', () async {
      when(
        () => storage.write(key: 'k', value: 'v'),
      ).thenAnswer((_) async {});

      await store.write('k', 'v');

      verify(() => storage.write(key: 'k', value: 'v')).called(1);
    });

    test('deletes a value', () async {
      when(() => storage.delete(key: 'k')).thenAnswer((_) async {});

      await store.delete('k');

      verify(() => storage.delete(key: 'k')).called(1);
    });
  });

  group('the storage of this phone', () {
    const channel = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );
    late Keychain platform;

    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      platform = Keychain();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, platform.answer);
    });

    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    List<(String, String)> written() => [
      for (final (key, value, _) in platform.writes) (key, value),
    ];

    test('keeps each value on this phone, out of the backups', () async {
      await SecureStore.ofThisPhone().write('session_token', 'abc');

      final (_, _, options) = platform.writes.last;
      expect(options['accessibility'], 'first_unlock_this_device');
      expect(options['synchronizable'], 'false');
    });

    test('writes again, once, what was written before', () async {
      platform.data['session_token'] = 'abc';

      expect(await SecureStore.ofThisPhone().read('session_token'), 'abc');
      expect(written(), [
        ('session_token', 'abc'),
        ('kept_on_this_phone', 'yes'),
      ]);
      for (final (_, _, options) in platform.writes) {
        expect(options['accessibility'], 'first_unlock_this_device');
      }

      platform.writes.clear();
      await SecureStore.ofThisPhone().read('session_token');
      expect(platform.writes, isEmpty);
    });

    test('a value written at once comes after the values before', () async {
      platform.data['renewal_end'] = 'before';

      await SecureStore.ofThisPhone().write('renewal_end', 'now');

      expect(written(), [
        ('renewal_end', 'before'),
        ('kept_on_this_phone', 'yes'),
        ('renewal_end', 'now'),
      ]);
    });

    test('a value deleted at once is gone after the move', () async {
      platform.data['renewal_end'] = 'before';

      await SecureStore.ofThisPhone().delete('renewal_end');

      expect(written(), [
        ('renewal_end', 'before'),
        ('kept_on_this_phone', 'yes'),
      ]);
      expect(platform.data, {'kept_on_this_phone': 'yes'});
    });

    test('writes nothing again until it can list the values', () async {
      platform
        ..data['session_token'] = 'abc'
        ..failsToList = true;
      final store = SecureStore.ofThisPhone();

      expect(await store.read('session_token'), 'abc');
      expect(platform.writes, isEmpty);

      platform.failsToList = false;
      await SecureStore.ofThisPhone().read('session_token');
      expect(written(), [
        ('session_token', 'abc'),
        ('kept_on_this_phone', 'yes'),
      ]);
    });
  });
}
