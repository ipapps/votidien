import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:votidien/app.dart';
import 'package:votidien/data/services/device_proof_service.dart';
import 'package:votidien/data/services/identity_service.dart';

void main() {
  // A constant: the website holds no code of the app, and the app none of the
  // website. The site reads the public files on its own origin.
  if (kIsWeb) {
    runApp(
      Site(
        repositories: SiteRepositories.connect(
          filesUrl: Uri.base.resolve('/'),
        ),
      ),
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
