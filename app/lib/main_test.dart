import 'package:flutter/material.dart';
import 'package:votidien/app.dart';
import 'package:votidien/data/services/device_proof_service.dart';
import 'package:votidien/data/services/identity_service.dart';
import 'package:votidien/domain/models/sign_in_provider.dart';

const _localUrl = String.fromEnvironment(
  'LOCAL_URL',
  defaultValue: 'http://127.0.0.1:3000',
);

/// Stands for Google and Apple against `server/tool/local.sh`. This entry point
/// is a separate file, so nothing here can reach a release build.
class LocalIdentity implements IdentityService {
  const LocalIdentity(this.voter);

  /// The local server takes this token as the name of the account.
  final String voter;

  @override
  SignInProvider get provider => SignInProvider.google;

  @override
  Future<String> requestIdToken() async => voter;
}

/// The local server accepts any proof.
class LocalDeviceProof implements DeviceProofService {
  const LocalDeviceProof();

  @override
  String get platform => 'android';

  @override
  Future<Map<String, String>> prove(String nonce) async {
    return {'platform': platform, 'token': 'local'};
  }
}

void main() {
  final url = Uri.parse(_localUrl);
  runApp(
    App(
      repositories: Repositories.connect(
        filesUrl: url,
        apiUrl: url,
        identities: const [
          LocalIdentity(
            String.fromEnvironment('LOCAL_VOTER', defaultValue: '1'),
          ),
        ],
        deviceProof: const LocalDeviceProof(),
      ),
    ),
  );
}
