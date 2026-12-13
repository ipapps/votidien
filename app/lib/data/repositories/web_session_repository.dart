import 'package:votidien/data/services/device_proof_service.dart';
import 'package:votidien/data/services/vote_api_client.dart';
import 'package:votidien/data/services/web_sign_in_service.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/sign_in_provider.dart';
import 'package:votidien/domain/models/web_sign_in.dart';

/// The session of the website. The browser keeps it in a cookie that this code
/// cannot read, and nothing else stays in the browser.
class WebSessionRepository {
  WebSessionRepository({
    required this._service,
    required this._apiClient,
    required this._googleClientId,
    required this._turnstileSiteKey,
  });

  final WebSignInService _service;
  final VoteApiClient _apiClient;
  final String _googleClientId;
  final String _turnstileSiteKey;

  String? _challenge;

  /// The account that was picked, until the check is done.
  (SignInProvider, String)? _identity;

  /// Only the server can tell whether the cookie is still good. The page asks
  /// it once, then remembers the answer.
  bool mayBeOpen = true;

  /// Throws [SignInFailed] if a script or the server is missing.
  Future<WebSignInOffer> prepare() async {
    _identity = null;
    try {
      final providers = await _service.prepare();
      final challenge = await _apiClient.fetchChallenge();
      _challenge = challenge;
      return WebSignInOffer(
        challenge: challenge,
        googleClientId: _googleClientId,
        providers: providers,
      );
    } on Exception {
      throw const SignInFailed();
    }
  }

  /// Throws [SignInCancelled] or [SignInFailed].
  Future<WebCheck> askApple() async {
    final challenge = _challenge ?? (throw const SignInFailed());
    final token = await _service.requestAppleToken(challenge);
    return identify(SignInProvider.apple, token);
  }

  /// Takes the token of an account, and says what the check must carry.
  WebCheck identify(SignInProvider provider, String idToken) {
    final challenge = _challenge ?? (throw const SignInFailed());
    _identity = (provider, idToken);
    return WebCheck(
      siteKey: _turnstileSiteKey,
      proof: attestationNonce(challenge, idToken),
    );
  }

  /// Throws [WebVoteClosed] or [SignInFailed]. Either way the challenge is
  /// spent, so a new try starts again from [prepare].
  Future<void> signIn(String ticket) async {
    final challenge = _challenge;
    final identity = _identity;
    _challenge = null;
    _identity = null;
    if (challenge == null || identity == null) throw const SignInFailed();
    final (provider, idToken) = identity;
    try {
      await _apiClient.signInFromWeb(
        provider: provider.name,
        idToken: idToken,
        challenge: challenge,
        proof: {'platform': 'web', 'turnstile': ticket},
      );
    } on VoteApiException catch (error) {
      throw error.isWebClosed ? const WebVoteClosed() : const SignInFailed();
    } on Exception {
      throw const SignInFailed();
    }
    mayBeOpen = true;
  }
}
