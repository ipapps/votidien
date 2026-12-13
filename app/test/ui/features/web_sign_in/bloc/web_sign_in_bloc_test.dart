import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/sign_in_provider.dart';
import 'package:votidien/domain/models/web_sign_in.dart';
import 'package:votidien/ui/features/web_sign_in/bloc/web_sign_in_bloc.dart';

import '../../../../helpers/fixtures.dart';

void main() {
  late MockWebSessionRepository repository;

  const offer = WebSignInOffer(
    challenge: 'abc',
    googleClientId: 'google-client',
    providers: [SignInProvider.apple, SignInProvider.google],
  );
  const check = WebCheck(siteKey: 'site-key', proof: 'proof');

  WebSignInBloc build() => WebSignInBloc(repository: repository);

  setUp(() => repository = MockWebSessionRepository());

  blocTest<WebSignInBloc, WebSignInState>(
    'prepares the scripts and the challenge, then shows the accounts',
    setUp: () => when(repository.prepare).thenAnswer((_) async => offer),
    build: build,
    act: (bloc) => bloc.add(const WebSignInStarted()),
    expect: () => const [WebSignInPreparing(), WebSignInReady(offer)],
  );

  blocTest<WebSignInBloc, WebSignInState>(
    'says so when they do not come, and can start again',
    setUp: () {
      when(repository.prepare).thenThrow(const SignInFailed());
    },
    build: build,
    act: (bloc) => bloc
      ..add(const WebSignInStarted())
      ..add(const WebSignInStarted()),
    expect: () => const [
      WebSignInPreparing(),
      WebSignInFailure(),
      WebSignInPreparing(),
      WebSignInFailure(),
    ],
  );

  blocTest<WebSignInBloc, WebSignInState>(
    'an account of Google leads to the check',
    setUp: () => when(
      () => repository.identify(SignInProvider.google, 'id'),
    ).thenReturn(check),
    build: build,
    seed: () => const WebSignInReady(offer),
    act: (bloc) => bloc.add(const WebSignInGoogleAnswered('id')),
    expect: () => const [WebSignInChecking(check)],
  );

  blocTest<WebSignInBloc, WebSignInState>(
    'an account of Apple leads to the same check',
    setUp: () {
      when(repository.askApple).thenAnswer((_) async => 'apple-id');
      when(
        () => repository.identify(SignInProvider.apple, 'apple-id'),
      ).thenReturn(check);
    },
    build: build,
    seed: () => const WebSignInReady(offer),
    act: (bloc) => bloc.add(const WebSignInAppleRequested()),
    expect: () => const [WebSignInChecking(check)],
  );

  blocTest<WebSignInBloc, WebSignInState>(
    'closing the window of Apple changes nothing',
    setUp: () => when(repository.askApple).thenThrow(const SignInCancelled()),
    build: build,
    seed: () => const WebSignInReady(offer),
    act: (bloc) => bloc.add(const WebSignInAppleRequested()),
    expect: () => const <WebSignInState>[],
  );

  blocTest<WebSignInBloc, WebSignInState>(
    'a refusal of Apple is a failure',
    setUp: () => when(repository.askApple).thenThrow(const SignInFailed()),
    build: build,
    seed: () => const WebSignInReady(offer),
    act: (bloc) => bloc.add(const WebSignInAppleRequested()),
    expect: () => const [WebSignInFailure()],
  );

  Future<void> googleWinsOver(
    void Function(Completer<String> apple) answer,
  ) async {
    final apple = Completer<String>();
    when(repository.prepare).thenAnswer((_) async => offer);
    when(repository.askApple).thenAnswer((_) => apple.future);
    when(
      () => repository.identify(SignInProvider.google, 'id'),
    ).thenReturn(check);
    final bloc = build()..add(const WebSignInStarted());
    await bloc.stream.firstWhere((state) => state is WebSignInReady);

    bloc
      ..add(const WebSignInAppleRequested())
      ..add(const WebSignInGoogleAnswered('id'));
    await bloc.stream.firstWhere((state) => state is WebSignInChecking);
    answer(apple);
    await Future<void>.delayed(Duration.zero);

    expect(bloc.state, const WebSignInChecking(check));
    verifyNever(() => repository.identify(SignInProvider.apple, any()));
    await bloc.close();
  }

  test(
    'an account of Apple that comes after Google is dropped',
    () => googleWinsOver((apple) => apple.complete('late')),
  );

  test(
    'a failure of Apple that comes after Google is dropped',
    () => googleWinsOver((apple) => apple.completeError(const SignInFailed())),
  );

  blocTest<WebSignInBloc, WebSignInState>(
    'the ticket opens the session',
    setUp: () =>
        when(() => repository.signIn('ticket')).thenAnswer((_) async {}),
    build: build,
    seed: () => const WebSignInChecking(check),
    act: (bloc) => bloc.add(const WebSignInChecked('ticket')),
    expect: () => const [WebSignInSending(), WebSignInDone()],
  );

  blocTest<WebSignInBloc, WebSignInState>(
    'a refused ticket is a failure',
    setUp: () =>
        when(() => repository.signIn('ticket')).thenThrow(const SignInFailed()),
    build: build,
    seed: () => const WebSignInChecking(check),
    act: (bloc) => bloc.add(const WebSignInChecked('ticket')),
    expect: () => const [WebSignInSending(), WebSignInFailure()],
  );

  blocTest<WebSignInBloc, WebSignInState>(
    'says that the website closed meanwhile',
    setUp: () => when(
      () => repository.signIn('ticket'),
    ).thenThrow(const WebVoteClosed()),
    build: build,
    seed: () => const WebSignInChecking(check),
    act: (bloc) => bloc.add(const WebSignInChecked('ticket')),
    expect: () => const [WebSignInSending(), WebSignInClosed()],
  );

  blocTest<WebSignInBloc, WebSignInState>(
    'a check that does not work is a failure',
    build: build,
    seed: () => const WebSignInChecking(check),
    act: (bloc) => bloc.add(const WebSignInCheckFailed()),
    expect: () => const [WebSignInFailure()],
  );

  blocTest<WebSignInBloc, WebSignInState>(
    'an answer that comes out of its step is ignored',
    build: build,
    seed: () => const WebSignInSending(),
    act: (bloc) => bloc
      ..add(const WebSignInGoogleAnswered('id'))
      ..add(const WebSignInAppleRequested())
      ..add(const WebSignInChecked('ticket')),
    expect: () => const <WebSignInState>[],
    verify: (_) => verifyZeroInteractions(repository),
  );
}
