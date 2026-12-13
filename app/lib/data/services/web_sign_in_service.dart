import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/sign_in_provider.dart';
import 'package:web_sign_in/web_sign_in.dart' as browser;

const googleScript = 'https://accounts.google.com/gsi/client';
const appleScript =
    'https://appleid.cdn-apple.com/appleauth/static/jsapi/appleid/1/fr_FR/'
    'appleid.auth.js';
const turnstileScript =
    'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit';

typedef ScriptLoader = Future<void> Function(String url);
typedef AppleTokenRequest = Future<String> Function({
  required String clientId,
  required Uri returnUrl,
  required String nonce,
});

/// The scripts of Google, Apple and Cloudflare. None is on the page before a
/// person asks to sign in, so a visitor who only looks is seen by nobody.
class WebSignInService {
  WebSignInService({
    required this._appleClientId,
    required this._appleReturnUrl,
    this._loadScript = browser.loadScript,
    this._askAppleToken = browser.askAppleToken,
  });

  final String _appleClientId;
  final Uri _appleReturnUrl;
  final ScriptLoader _loadScript;
  final AppleTokenRequest _askAppleToken;

  /// Loads the scripts, and lists the ways to sign in that this browser
  /// allows: a blocker that stops one of them leaves the other.
  ///
  /// Throws [SignInFailed] without any of them, or without the check.
  Future<List<SignInProvider>> prepare() async {
    final check = _isLoaded(turnstileScript);
    final apple = _isLoaded(appleScript);
    final google = _isLoaded(googleScript);
    final providers = [
      if (await apple) SignInProvider.apple,
      if (await google) SignInProvider.google,
    ];
    if (!await check || providers.isEmpty) throw const SignInFailed();
    return providers;
  }

  Future<bool> _isLoaded(String url) async {
    try {
      await _loadScript(url);
      return true;
    } on Object {
      return false;
    }
  }

  /// Throws [SignInCancelled] if the person closes the window, and
  /// [SignInFailed] if Apple refuses.
  Future<String> requestAppleToken(String challenge) async {
    try {
      return await _askAppleToken(
        clientId: _appleClientId,
        returnUrl: _appleReturnUrl,
        nonce: challenge,
      );
    } on browser.AppleWindowClosed {
      throw const SignInCancelled();
    } on Object {
      throw const SignInFailed();
    }
  }
}
