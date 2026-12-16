import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/sign_in_provider.dart';

/// Asks Google or Apple for a signed identity token. No email, name or photo
/// is read: the token goes to the server, which keeps a fingerprint of it.
abstract interface class IdentityService {
  SignInProvider get provider;

  /// Throws [SignInCancelled] if the person closes the window.
  Future<String> requestIdToken();
}

class GoogleIdentityService implements IdentityService {
  GoogleIdentityService({
    required this._googleSignIn,
    required this._iosClientId,
    required this._serverClientId,
  });

  final GoogleSignIn _googleSignIn;
  final String? _iosClientId;
  final String _serverClientId;

  /// `initialize` may only be called once, unless it failed.
  Future<void>? _initialized;

  @override
  SignInProvider get provider => SignInProvider.google;

  @override
  Future<String> requestIdToken() async {
    final initialized = _initialized ??= _googleSignIn.initialize(
      clientId: _iosClientId,
      serverClientId: _serverClientId,
    );
    try {
      await initialized;
    } on Exception {
      // A start that failed, offline for instance, is tried at the next one.
      _initialized = null;
      throw const SignInFailed();
    }

    final GoogleSignInAccount account;
    try {
      account = await _googleSignIn.authenticate();
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) {
        throw const SignInCancelled();
      }
      throw const SignInFailed();
    }

    final idToken = account.authentication.idToken;
    // The app has its own session now and needs no Google session.
    await _googleSignIn.signOut();
    return idToken ?? (throw const SignInFailed());
  }
}

typedef AppleCredentialRequest =
    Future<AuthorizationCredentialAppleID> Function();

class AppleIdentityService implements IdentityService {
  AppleIdentityService({required this._requestCredential});

  /// Asks for no scope, so Apple sends neither email nor name.
  factory AppleIdentityService.real() {
    return AppleIdentityService(
      requestCredential: () =>
          SignInWithApple.getAppleIDCredential(scopes: const []),
    );
  }

  final AppleCredentialRequest _requestCredential;

  @override
  SignInProvider get provider => SignInProvider.apple;

  @override
  Future<String> requestIdToken() async {
    final AuthorizationCredentialAppleID credential;
    try {
      credential = await _requestCredential();
    } on SignInWithAppleAuthorizationException catch (error) {
      if (error.code == AuthorizationErrorCode.canceled) {
        throw const SignInCancelled();
      }
      throw const SignInFailed();
    } on SignInWithAppleException {
      throw const SignInFailed();
    }
    return credential.identityToken ?? (throw const SignInFailed());
  }
}
