part of 'sign_in_bloc.dart';

sealed class SignInEvent extends Equatable {
  const SignInEvent();
}

final class SignInRequested extends SignInEvent {
  const SignInRequested(this.provider);

  final SignInProvider provider;

  @override
  List<Object> get props => [provider];
}
