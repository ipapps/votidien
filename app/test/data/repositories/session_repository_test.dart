import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/data/repositories/session_repository.dart';
import 'package:votidien/data/services/device_proof_service.dart';
import 'package:votidien/data/services/identity_service.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/sign_in_provider.dart';

import '../../helpers/fixtures.dart';

class MockIdentity extends Mock implements IdentityService {}

class MockDeviceProof extends Mock implements DeviceProofService {}

void main() {
  late MockIdentity apple;
  late MockIdentity google;
  late MockDeviceProof deviceProof;
  late MockVoteApiClient client;
  late MockSecureStore store;
  late SessionRepository repository;

  const proof = {'platform': 'ios', 'keyId': 'k', 'attestation': 'a'};

  setUp(() {
    apple = MockIdentity();
    google = MockIdentity();
    deviceProof = MockDeviceProof();
    client = MockVoteApiClient();
    store = MockSecureStore();
    when(() => apple.provider).thenReturn(SignInProvider.apple);
    when(() => google.provider).thenReturn(SignInProvider.google);
    repository = SessionRepository(
      identities: [apple, google],
      deviceProof: deviceProof,
      apiClient: client,
      store: store,
    );
  });

  void signInWorks() {
    when(google.requestIdToken).thenAnswer((_) async => 'id');
    when(client.fetchChallenge).thenAnswer((_) async => 'abc');
    when(() => deviceProof.prove(any())).thenAnswer((_) async => proof);
    when(
      () => client.signIn(
        provider: 'google',
        idToken: 'id',
        challenge: 'abc',
        proof: proof,
      ),
    ).thenAnswer((_) async => 'session');
    when(
      () => store.write('session_token', 'session'),
    ).thenAnswer((_) async {});
  }

  test('lists the ways to sign in on this device', () {
    expect(repository.providers, [SignInProvider.apple, SignInProvider.google]);
  });

  test('reads and clears the session', () async {
    when(() => store.read('session_token')).thenAnswer((_) async => 'session');
    when(() => store.delete('session_token')).thenAnswer((_) async {});

    expect(await repository.readToken(), 'session');
    await repository.clearSession();

    verify(() => store.delete('session_token')).called(1);
  });

  test('signs in with the proof tied to the challenge and the token', () async {
    signInWorks();

    await repository.signIn(SignInProvider.google);

    verify(() => deviceProof.prove(attestationNonce('abc', 'id'))).called(1);
    verify(() => store.write('session_token', 'session')).called(1);
    verifyNever(apple.requestIdToken);
  });

  test('a cancellation goes through untouched', () {
    when(google.requestIdToken).thenThrow(const SignInCancelled());

    expect(
      repository.signIn(SignInProvider.google),
      throwsA(isA<SignInCancelled>()),
    );
  });

  test('a refused server is a failure', () {
    signInWorks();
    when(client.fetchChallenge).thenThrow(Exception('network'));

    expect(
      repository.signIn(SignInProvider.google),
      throwsA(isA<SignInFailed>()),
    );
  });

  test('a refused device is a failure', () {
    signInWorks();
    when(() => deviceProof.prove(any())).thenThrow(Exception('no proof'));

    expect(
      repository.signIn(SignInProvider.google),
      throwsA(isA<SignInFailed>()),
    );
  });
}
