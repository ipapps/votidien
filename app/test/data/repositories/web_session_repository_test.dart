import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/data/repositories/web_session_repository.dart';
import 'package:votidien/data/services/device_proof_service.dart';
import 'package:votidien/data/services/vote_api_client.dart';
import 'package:votidien/data/services/web_sign_in_service.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/sign_in_provider.dart';
import 'package:votidien/domain/models/web_sign_in.dart';

import '../../helpers/fixtures.dart';

class MockWebSignInService extends Mock implements WebSignInService {}

void main() {
  late MockWebSignInService service;
  late MockVoteApiClient client;
  late WebSessionRepository repository;

  const providers = [SignInProvider.apple, SignInProvider.google];

  setUp(() {
    service = MockWebSignInService();
    client = MockVoteApiClient();
    repository = WebSessionRepository(
      service: service,
      apiClient: client,
      googleClientId: 'google-client',
      turnstileSiteKey: 'site-key',
    );
    when(service.prepare).thenAnswer((_) async => providers);
    when(client.fetchChallenge).thenAnswer((_) async => 'abc');
  });

  void serverAnswers([Exception? refusal]) {
    final call = when(
      () => client.signInFromWeb(
        provider: any(named: 'provider'),
        idToken: any(named: 'idToken'),
        challenge: any(named: 'challenge'),
        proof: any(named: 'proof'),
      ),
    );
    if (refusal == null) {
      call.thenAnswer((_) async {});
    } else {
      call.thenThrow(refusal);
    }
  }

  // The token must carry the challenge, so it comes before the account.
  test('a new page may have a session, until the server says', () {
    expect(repository.mayBeOpen, isTrue);
  });

  test('the challenge is ready before anybody picks an account', () async {
    expect(
      await repository.prepare(),
      const WebSignInOffer(
        challenge: 'abc',
        googleClientId: 'google-client',
        providers: providers,
      ),
    );
  });

  test('a missing script or a silent server is a failure', () async {
    when(client.fetchChallenge).thenThrow(Exception('network'));
    await expectLater(repository.prepare(), throwsA(isA<SignInFailed>()));

    when(service.prepare).thenThrow(const SignInFailed());
    await expectLater(repository.prepare(), throwsA(isA<SignInFailed>()));
  });

  test('the check is tied to the challenge and to the account', () async {
    await repository.prepare();

    expect(
      repository.identify(SignInProvider.google, 'id'),
      WebCheck(siteKey: 'site-key', proof: attestationNonce('abc', 'id')),
    );
  });

  test('Apple signs the same challenge', () async {
    when(
      () => service.requestAppleToken('abc'),
    ).thenAnswer((_) async => 'apple-id');
    serverAnswers();
    await repository.prepare();

    final token = await repository.askApple();
    expect(
      repository.identify(SignInProvider.apple, token),
      WebCheck(siteKey: 'site-key', proof: attestationNonce('abc', 'apple-id')),
    );
    await repository.signIn('ticket');

    verify(
      () => client.signInFromWeb(
        provider: 'apple',
        idToken: 'apple-id',
        challenge: 'abc',
        proof: {'platform': 'web', 'turnstile': 'ticket'},
      ),
    ).called(1);
  });

  test('Apple answering after Google leaves the account of Google', () async {
    when(
      () => service.requestAppleToken('abc'),
    ).thenAnswer((_) async => 'apple-id');
    serverAnswers();
    await repository.prepare();
    repository.identify(SignInProvider.google, 'id');

    await repository.askApple();
    await repository.signIn('ticket');

    verify(
      () => client.signInFromWeb(
        provider: 'google',
        idToken: 'id',
        challenge: 'abc',
        proof: {'platform': 'web', 'turnstile': 'ticket'},
      ),
    ).called(1);
  });

  test('a cancellation goes through untouched', () async {
    when(
      () => service.requestAppleToken('abc'),
    ).thenThrow(const SignInCancelled());
    await repository.prepare();

    expect(repository.askApple(), throwsA(isA<SignInCancelled>()));
  });

  test('signs in with Google, and the session may be open again', () async {
    serverAnswers();
    repository.mayBeOpen = false;
    await repository.prepare();
    repository.identify(SignInProvider.google, 'id');

    await repository.signIn('ticket');

    expect(repository.mayBeOpen, isTrue);
    verify(
      () => client.signInFromWeb(
        provider: 'google',
        idToken: 'id',
        challenge: 'abc',
        proof: {'platform': 'web', 'turnstile': 'ticket'},
      ),
    ).called(1);
  });

  test('a closed website is told from a refusal', () async {
    repository.mayBeOpen = false;
    for (final (refusal, failure) in [
      (
        const VoteApiException(403, code: 'web_closed'),
        isA<WebVoteClosed>(),
      ),
      (const VoteApiException(401, code: 'unauthorized'), isA<SignInFailed>()),
      (Exception('network'), isA<SignInFailed>()),
    ]) {
      serverAnswers(refusal);
      await repository.prepare();
      repository.identify(SignInProvider.google, 'id');

      await expectLater(repository.signIn('ticket'), throwsA(failure));
      expect(repository.mayBeOpen, isFalse);
    }
  });

  test('a challenge and an account only serve once', () async {
    serverAnswers();
    await repository.prepare();
    repository.identify(SignInProvider.google, 'id');
    await repository.signIn('ticket');

    await expectLater(
      repository.signIn('ticket'),
      throwsA(isA<SignInFailed>()),
    );
    expect(
      () => repository.identify(SignInProvider.google, 'id'),
      throwsA(isA<SignInFailed>()),
    );
    await expectLater(repository.askApple(), throwsA(isA<SignInFailed>()));
  });

  test('preparing again forgets the account', () async {
    serverAnswers();
    await repository.prepare();
    repository.identify(SignInProvider.google, 'id');
    await repository.prepare();

    expect(repository.signIn('ticket'), throwsA(isA<SignInFailed>()));
  });

  test('the erasure page is the one of the voting server', () {
    final page = Uri.parse('http://localhost:3000/suppression');
    when(() => client.erasurePage).thenReturn(page);

    expect(repository.erasurePage, page);
  });
}
