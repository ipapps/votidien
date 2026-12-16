import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:votidien/data/repositories/web_session_repository.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/sign_in_provider.dart';
import 'package:votidien/domain/models/web_sign_in.dart';

part 'web_sign_in_event.dart';
part 'web_sign_in_state.dart';

/// The sign-in of the website, in two steps that the app does not have: the
/// account first, with the own button of Google, then the check of Cloudflare,
/// which carries the print of that account.
class WebSignInBloc extends Bloc<WebSignInEvent, WebSignInState> {
  WebSignInBloc({required this._repository})
    : super(const WebSignInPreparing()) {
    on<WebSignInStarted>(_onStarted);
    on<WebSignInGoogleAnswered>(_onGoogleAnswered);
    on<WebSignInAppleRequested>(_onAppleRequested);
    on<WebSignInChecked>(_onChecked);
    on<WebSignInCheckFailed>(
      (event, emit) => emit(const WebSignInFailure()),
    );
  }

  final WebSessionRepository _repository;

  Future<void> _onStarted(
    WebSignInStarted event,
    Emitter<WebSignInState> emit,
  ) async {
    emit(const WebSignInPreparing());
    try {
      emit(WebSignInReady(await _repository.prepare()));
    } on SignInFailed {
      emit(const WebSignInFailure());
    }
  }

  void _onGoogleAnswered(
    WebSignInGoogleAnswered event,
    Emitter<WebSignInState> emit,
  ) {
    if (state is! WebSignInReady) return;
    emit(
      WebSignInChecking(
        _repository.identify(SignInProvider.google, event.idToken),
      ),
    );
  }

  /// The zones stay on screen behind the window of Apple: closing it changes
  /// nothing, and the same challenge is still good. An answer that comes after
  /// the page moved on, with a Google account or another challenge, is dropped.
  Future<void> _onAppleRequested(
    WebSignInAppleRequested event,
    Emitter<WebSignInState> emit,
  ) async {
    final asked = state;
    if (asked is! WebSignInReady) return;
    try {
      final token = await _repository.askApple();
      if (state != asked) return;
      emit(
        WebSignInChecking(_repository.identify(SignInProvider.apple, token)),
      );
    } on SignInCancelled {
      // The zones stay as they were.
    } on SignInFailed {
      if (state == asked) emit(const WebSignInFailure());
    }
  }

  Future<void> _onChecked(
    WebSignInChecked event,
    Emitter<WebSignInState> emit,
  ) async {
    if (state is! WebSignInChecking) return;
    emit(const WebSignInSending());
    try {
      await _repository.signIn(event.ticket);
      emit(const WebSignInDone());
    } on WebVoteClosed {
      emit(const WebSignInClosed());
    } on SignInFailed {
      emit(const WebSignInFailure());
    }
  }
}
