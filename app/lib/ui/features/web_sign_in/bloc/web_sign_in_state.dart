part of 'web_sign_in_bloc.dart';

sealed class WebSignInState extends Equatable {
  const WebSignInState();

  @override
  List<Object> get props => [];
}

/// The scripts and the challenge are on their way.
final class WebSignInPreparing extends WebSignInState {
  const WebSignInPreparing();
}

final class WebSignInReady extends WebSignInState {
  const WebSignInReady(this.offer);

  final WebSignInOffer offer;

  @override
  List<Object> get props => [offer];
}

/// The account is known, Cloudflare looks at the browser.
final class WebSignInChecking extends WebSignInState {
  const WebSignInChecking(this.check);

  final WebCheck check;

  @override
  List<Object> get props => [check];
}

final class WebSignInSending extends WebSignInState {
  const WebSignInSending();
}

final class WebSignInDone extends WebSignInState {
  const WebSignInDone();
}

final class WebSignInFailure extends WebSignInState {
  const WebSignInFailure();
}

/// The website stopped voting meanwhile.
final class WebSignInClosed extends WebSignInState {
  const WebSignInClosed();
}
