import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:votidien/app.dart';
import 'package:votidien/data/services/device_proof_service.dart';
import 'package:votidien/data/services/identity_service.dart';
import 'package:votidien/data/services/web_sign_in_service.dart';

void main() {
  // Constants: the website holds no code of the app, the app none of the
  // website, and the live view none of the voting page. The site reads the
  // public files on its own origin.
  if (kIsWeb) {
    final origin = Uri.base.resolve('/');
    runApp(
      const bool.fromEnvironment('VOTING_PAGE')
          ? VotingSite(repositories: _votingSite(origin))
          : Site(repositories: SiteRepositories.connect(filesUrl: origin)),
    );
    return;
  }

  final google = GoogleIdentityService(
    googleSignIn: GoogleSignIn.instance,
    iosClientId: Platform.isIOS
        ? const String.fromEnvironment('GOOGLE_IOS_CLIENT_ID')
        : null,
    serverClientId: const String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID'),
  );

  runApp(
    App(
      repositories: Repositories.connect(
        filesUrl: Uri.parse(const String.fromEnvironment('FILES_URL')),
        apiUrl: Uri.parse(const String.fromEnvironment('API_URL')),
        // Apple only exists on iOS: on Android it would need a web flow.
        identities: [
          if (Platform.isIOS) AppleIdentityService.real(),
          google,
        ],
        deviceProof: Platform.isIOS
            ? AppleDeviceProof()
            : GoogleDeviceProof(
                cloudProjectNumber: const int.fromEnvironment(
                  'PLAY_CLOUD_PROJECT_NUMBER',
                ),
              ),
      ),
    ),
  );
}

VotingSiteRepositories _votingSite(Uri origin) {
  return VotingSiteRepositories.connect(
    filesUrl: origin,
    apiUrl: Uri.parse(const String.fromEnvironment('API_URL')),
    signIn: WebSignInService(
      appleClientId: const String.fromEnvironment('APPLE_WEB_CLIENT_ID'),
      // Apple only accepts this exact address, with its final slash.
      appleReturnUrl: origin.resolve('voter/'),
    ),
    // The app asks for its tokens with the same client.
    googleClientId: const String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID'),
    turnstileSiteKey: const String.fromEnvironment('TURNSTILE_SITE_KEY'),
  );
}
