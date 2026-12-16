@TestOn('vm')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:web_sign_in/web_sign_in.dart';

/// What a phone gets: the sign-in of the website is not there.
void main() {
  test('no script loads', () {
    expect(
      loadScript('https://accounts.google.com/gsi/client'),
      throwsUnsupportedError,
    );
  });

  test('no window of Apple opens', () {
    expect(
      askAppleToken(
        clientId: 'fr.votidien.web',
        returnUrl: Uri.parse('https://votidien.test/retour'),
        nonce: 'n-1',
      ),
      throwsUnsupportedError,
    );
  });

  test('there is no frame to tell', () {
    expect(() => tellFrame(canVote: true), returnsNormally);
  });

  test('requests go without any cookie of a browser', () {
    expect(cookieClient(), isA<http.Client>());
  });
}
