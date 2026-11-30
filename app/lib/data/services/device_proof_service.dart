import 'dart:convert';

import 'package:app_attest/app_attest.dart';
import 'package:crypto/crypto.dart';

/// The value a device proof must carry. The server computes the same one, which
/// ties the proof to this challenge and to this identity token.
String attestationNonce(String challenge, String idToken) {
  return sha256.convert(utf8.encode('$challenge:$idToken')).toString();
}

/// Proves that the request comes from the real app on a real device.
abstract interface class DeviceProofService {
  String get platform;

  /// The `proof` object of `POST /v1/auth`.
  Future<Map<String, String>> prove(String nonce);
}

class AppleDeviceProof implements DeviceProofService {
  @override
  String get platform => 'ios';

  @override
  Future<Map<String, String>> prove(String nonce) async {
    final keyId = await AppAttest.generateKey();
    final attestation = await AppAttest.attestKey(
      keyId: keyId,
      challenge: nonce,
    );
    return {
      'platform': platform,
      'keyId': attestation.keyId,
      'attestation': attestation.attestationObject,
    };
  }
}

class GoogleDeviceProof implements DeviceProofService {
  GoogleDeviceProof({required this._cloudProjectNumber});

  final int _cloudProjectNumber;

  @override
  String get platform => 'android';

  @override
  Future<Map<String, String>> prove(String nonce) async {
    final token = await AppAttest.requestClassicPlayIntegrityToken(
      nonce: nonce,
      cloudProjectNumber: _cloudProjectNumber,
    );
    return {'platform': platform, 'token': token};
  }
}
