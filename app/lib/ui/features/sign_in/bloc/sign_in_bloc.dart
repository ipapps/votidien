import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:votidien/data/repositories/session_repository.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/sign_in_provider.dart';

part 'sign_in_event.dart';
part 'sign_in_state.dart';

class SignInBloc extends Bloc<SignInEvent, SignInState> {
  SignInBloc({required SessionRepository repository})
    : _repository = repository,
      super(SignInIdle(providers: repository.providers)) {
    on<SignInRequested>(_onRequested);
  }

  final SessionRepository _repository;

  Future<void> _onRequested(
    SignInRequested event,
    Emitter<SignInState> emit,
  ) async {
    emit(const SignInWorking());
    try {
      await _repository.signIn(event.provider);
      emit(const SignInDone());
    } on SignInCancelled {
      emit(SignInIdle(providers: _repository.providers));
    } on SignInFailed {
      emit(SignInIdle(providers: _repository.providers, failed: true));
    }
  }
}
