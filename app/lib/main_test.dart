import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:votidien/app.dart';
import 'package:votidien/data/services/device_proof_service.dart';
import 'package:votidien/data/services/identity_service.dart';
import 'package:votidien/data/services/web_sign_in_service.dart';
import 'package:votidien/domain/models/sign_in_provider.dart';
import 'package:web_sign_in/web_sign_in.dart' as browser;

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

/// Stands for Google and Apple on the voting page: the button of Apple answers
/// with the name of the account, and the own button of Google is not there.
/// The check of Cloudflare is real, with a key that it gives for trials.
WebSignInService localWebSignIn(
  String voter, {
  ScriptLoader loadScript = browser.loadScript,
}) {
  return WebSignInService(
    appleClientId: 'local',
    appleReturnUrl: Uri.parse('http://localhost:8080/voter/'),
    loadScript: (url) async {
      if (url == googleScript) throw StateError('Not in a local trial');
      if (url == turnstileScript) await loadScript(url);
    },
    askAppleToken: ({
      required clientId,
      required returnUrl,
      required nonce,
    }) async => voter,
  );
}

const _voter = String.fromEnvironment('LOCAL_VOTER', defaultValue: '1');

/// The voting page on the web, the app elsewhere, both on the local server.
Widget localEntry({required bool web}) {
  final url = Uri.parse(_localUrl);
  if (web) {
    return VotingSite(
      repositories: VotingSiteRepositories.connect(
        // Through the website, as in production.
        filesUrl: Uri.base.resolve('/'),
        apiUrl: url,
        signIn: localWebSignIn(_voter),
        googleClientId: 'local',
        // A key of Cloudflare that always lets through.
        turnstileSiteKey: '1x00000000000000000000AA',
      ),
    );
  }

  return App(
    repositories: Repositories.connect(
      filesUrl: url,
      apiUrl: url,
      identities: const [LocalIdentity(_voter)],
      deviceProof: const LocalDeviceProof(),
    ),
  );
}

void main() => runApp(localEntry(web: kIsWeb));
