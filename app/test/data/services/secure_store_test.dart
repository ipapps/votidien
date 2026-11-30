import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/data/services/secure_store.dart';

class MockStorage extends Mock implements FlutterSecureStorage {}

void main() {
  late MockStorage storage;
  late SecureStore store;

  setUp(() {
    storage = MockStorage();
    store = SecureStore(storage: storage);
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
}
