import 'package:app_attest/app_attest.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:votidien/data/services/device_proof_service.dart';

class FakePlatform extends AppAttestPlatform with MockPlatformInterfaceMixin {
  String? attestedKey;
  String? attestedChallenge;
  String? nonce;
  int? cloudProjectNumber;

  @override
  Future<String> generateKey() async => 'key';

  @override
  Future<Map<dynamic, dynamic>> attestKey({
    required String keyId,
    required String challenge,
  }) async {
    attestedKey = keyId;
    attestedChallenge = challenge;
    return {'keyId': keyId, 'attestationObject': 'object'};
  }

  @override
  Future<String> requestClassicPlayIntegrityToken({
    required String nonce,
    required int cloudProjectNumber,
  }) async {
    this.nonce = nonce;
    this.cloudProjectNumber = cloudProjectNumber;
    return 'token';
  }
}

void main() {
  late FakePlatform platform;

  setUp(() {
    platform = FakePlatform();
    AppAttestPlatform.instance = platform;
  });

  test('the nonce is the one the server computes', () {
    // printf 'abc:token' | shasum -a 256, also tested on the server.
    expect(
      attestationNonce('abc', 'token'),
      'f5c8a60746e6b0db84ebf8fdad53bcf223ae9663ccac53422156a547f86c2027',
    );
  });

  test('on iOS, a new key attests the nonce', () async {
    final proof = await AppleDeviceProof().prove('nonce');

    expect(platform.attestedKey, 'key');
    expect(platform.attestedChallenge, 'nonce');
    expect(proof, {
      'platform': 'ios',
      'keyId': 'key',
      'attestation': 'object',
    });
  });

  test('on Android, Play Integrity carries the nonce', () async {
    final service = GoogleDeviceProof(cloudProjectNumber: 42);

    final proof = await service.prove('nonce');

    expect(platform.nonce, 'nonce');
    expect(platform.cloudProjectNumber, 42);
    expect(proof, {'platform': 'android', 'token': 'token'});
  });
}
