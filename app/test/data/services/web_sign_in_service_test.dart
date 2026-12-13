import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/data/services/web_sign_in_service.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/sign_in_provider.dart';
import 'package:web_sign_in/web_sign_in.dart';

void main() {
  late List<String> asked;
  late Set<String> blocked;
  late (String, Uri, String) sentToApple;
  Exception? appleAnswer;

  WebSignInService build() {
    return WebSignInService(
      appleClientId: 'dev.test.web',
      appleReturnUrl: Uri.parse('https://votidien.test/voter/'),
      loadScript: (url) async {
        asked.add(url);
        if (blocked.contains(url)) throw StateError('Blocked: $url');
      },
      askAppleToken:
          ({required clientId, required returnUrl, required nonce}) async {
            sentToApple = (clientId, returnUrl, nonce);
            if (appleAnswer case final refusal?) throw refusal;
            return 'apple-token';
          },
    );
  }

  setUp(() {
    asked = [];
    blocked = {};
    appleAnswer = null;
  });

  test('loads nothing before somebody signs in', () {
    build();

    expect(asked, isEmpty);
  });

  test('loads the three scripts, then offers Apple and Google', () async {
    expect(await build().prepare(), [
      SignInProvider.apple,
      SignInProvider.google,
    ]);
    expect(
      asked,
      unorderedEquals([googleScript, appleScript, turnstileScript]),
    );
  });

  test('a blocked account leaves the other one', () async {
    blocked = {googleScript};
    expect(await build().prepare(), [SignInProvider.apple]);

    blocked = {appleScript};
    expect(await build().prepare(), [SignInProvider.google]);
  });

  test('without any account, nobody signs in', () {
    blocked = {googleScript, appleScript};

    expect(build().prepare(), throwsA(isA<SignInFailed>()));
  });

  test('without the check, nobody signs in', () {
    blocked = {turnstileScript};

    expect(build().prepare(), throwsA(isA<SignInFailed>()));
  });

  test('Apple gets the challenge and the address it knows', () async {
    expect(await build().requestAppleToken('abc'), 'apple-token');
    expect(sentToApple, (
      'dev.test.web',
      Uri.parse('https://votidien.test/voter/'),
      'abc',
    ));
  });

  test('closing the window of Apple is a cancellation', () {
    appleAnswer = const AppleWindowClosed();

    expect(build().requestAppleToken('abc'), throwsA(isA<SignInCancelled>()));
  });

  test('a refusal of Apple is a failure', () {
    appleAnswer = Exception('invalid_client');

    expect(build().requestAppleToken('abc'), throwsA(isA<SignInFailed>()));
  });

  test('outside a browser, there is no script and no window', () {
    final service = WebSignInService(
      appleClientId: 'dev.test.web',
      appleReturnUrl: Uri.parse('https://votidien.test/voter/'),
    );

    expect(service.prepare(), throwsA(isA<SignInFailed>()));
    expect(service.requestAppleToken('abc'), throwsA(isA<SignInFailed>()));
  });
}
