import 'package:votidien/data/services/device_proof_service.dart';
import 'package:votidien/data/services/identity_service.dart';
import 'package:votidien/data/services/secure_store.dart';
import 'package:votidien/data/services/vote_api_client.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/sign_in_provider.dart';

const _sessionKey = 'session_token';

class SessionRepository {
  SessionRepository({
    required this._identities,
    required this._deviceProof,
    required this._apiClient,
    required this._store,
  });

  final List<IdentityService> _identities;
  final DeviceProofService _deviceProof;
  final VoteApiClient _apiClient;
  final SecureStore _store;

  /// The ways to sign in on this device: Apple only exists on iOS.
  List<SignInProvider> get providers {
    return _identities.map((identity) => identity.provider).toList();
  }

  Future<String?> readToken() => _store.read(_sessionKey);

  Future<void> clearSession() => _store.delete(_sessionKey);

  /// Throws [SignInCancelled] if the person gives up, and [SignInFailed] if
  /// any step fails.
  Future<void> signIn(SignInProvider provider) async {
    final identity = _identities.firstWhere(
      (identity) => identity.provider == provider,
    );
    final idToken = await identity.requestIdToken();
    try {
      final challenge = await _apiClient.fetchChallenge();
      final proof = await _deviceProof.prove(
        attestationNonce(challenge, idToken),
      );
      final token = await _apiClient.signIn(
        provider: provider.name,
        idToken: idToken,
        challenge: challenge,
        proof: proof,
      );
      await _store.write(_sessionKey, token);
    } on Exception {
      throw const SignInFailed();
    }
  }
}
