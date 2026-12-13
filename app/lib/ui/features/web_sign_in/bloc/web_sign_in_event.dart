part of 'web_sign_in_bloc.dart';

sealed class WebSignInEvent extends Equatable {
  const WebSignInEvent();

  @override
  List<Object> get props => [];
}

/// The screen opened, or the person tries again.
final class WebSignInStarted extends WebSignInEvent {
  const WebSignInStarted();
}

final class WebSignInGoogleAnswered extends WebSignInEvent {
  const WebSignInGoogleAnswered(this.idToken);

  final String idToken;

  @override
  List<Object> get props => [idToken];
}

final class WebSignInAppleRequested extends WebSignInEvent {
  const WebSignInAppleRequested();
}

/// Cloudflare gave its ticket.
final class WebSignInChecked extends WebSignInEvent {
  const WebSignInChecked(this.ticket);

  final String ticket;

  @override
  List<Object> get props => [ticket];
}

final class WebSignInCheckFailed extends WebSignInEvent {
  const WebSignInCheckFailed();
}
