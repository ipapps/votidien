import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/sign_in_provider.dart';
import 'package:votidien/ui/features/sign_in/bloc/sign_in_bloc.dart';

import '../../../../helpers/fixtures.dart';

void main() {
  late MockSessionRepository repository;

  const providers = [SignInProvider.apple, SignInProvider.google];

  setUp(() {
    repository = MockSessionRepository();
    when(() => repository.providers).thenReturn(providers);
  });

  SignInBloc build() => SignInBloc(repository: repository);

  test('offers the ways to sign in of this device', () {
    expect(build().state, const SignInIdle(providers: providers));
  });

  blocTest<SignInBloc, SignInState>(
    'signs in',
    setUp: () => when(
      () => repository.signIn(SignInProvider.google),
    ).thenAnswer((_) async {}),
    build: build,
    act: (bloc) => bloc.add(const SignInRequested(SignInProvider.google)),
    expect: () => const [SignInWorking(), SignInDone()],
  );

  blocTest<SignInBloc, SignInState>(
    'a closed window comes back without a message',
    setUp: () => when(
      () => repository.signIn(SignInProvider.google),
    ).thenThrow(const SignInCancelled()),
    build: build,
    act: (bloc) => bloc.add(const SignInRequested(SignInProvider.google)),
    expect: () => const [SignInWorking(), SignInIdle(providers: providers)],
  );

  blocTest<SignInBloc, SignInState>(
    'a failure says so',
    setUp: () => when(
      () => repository.signIn(SignInProvider.apple),
    ).thenThrow(const SignInFailed()),
    build: build,
    act: (bloc) => bloc.add(const SignInRequested(SignInProvider.apple)),
    expect: () => const [
      SignInWorking(),
      SignInIdle(providers: providers, failed: true),
    ],
  );

  test('the idle state starts without a failure', () {
    expect(
      build().state,
      isA<SignInIdle>().having((state) => state.failed, 'failed', isFalse),
    );
  });

  test('the ways to sign in and the failure each tell two states apart', () {
    const idle = SignInIdle(providers: providers);

    expect(
      const SignInIdle(providers: [SignInProvider.apple]),
      isNot(idle),
    );
    expect(
      const SignInIdle(providers: providers, failed: true),
      isNot(idle),
    );
  });
}
