part of 'sign_in_bloc.dart';

sealed class SignInState extends Equatable {
  const SignInState();

  @override
  List<Object> get props => [];
}

final class SignInIdle extends SignInState {
  const SignInIdle({required this.providers, this.failed = false});

  final List<SignInProvider> providers;
  final bool failed;

  @override
  List<Object> get props => [providers, failed];
}

final class SignInWorking extends SignInState {
  const SignInWorking();
}

final class SignInDone extends SignInState {
  const SignInDone();
}
