import 'package:equatable/equatable.dart';
import 'package:votidien/domain/models/sign_in_provider.dart';

/// One sign-in on the website, ready for the person to pick their account.
class WebSignInOffer extends Equatable {
  const WebSignInOffer({
    required this.challenge,
    required this.googleClientId,
    required this.providers,
  });

  /// Single use, from the voting server. It comes back inside the token.
  final String challenge;
  final String googleClientId;

  /// Those whose script the browser accepted to load.
  final List<SignInProvider> providers;

  @override
  List<Object> get props => [challenge, googleClientId, providers];
}

/// The account is known: what is left is to look like a person.
class WebCheck extends Equatable {
  const WebCheck({required this.siteKey, required this.proof});

  final String siteKey;

  /// Ties the check to this challenge and to this account.
  final String proof;

  @override
  List<Object> get props => [siteKey, proof];
}
