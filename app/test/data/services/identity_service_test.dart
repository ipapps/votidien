import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:mocktail/mocktail.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:sign_in_with_apple_platform_interface/sign_in_with_apple_platform_interface.dart';
import 'package:votidien/data/services/identity_service.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/sign_in_provider.dart';

class MockGoogleSignIn extends Mock implements GoogleSignIn {}

class MockAccount extends Mock implements GoogleSignInAccount {}

class FakeApplePlatform extends SignInWithApplePlatform
    with MockPlatformInterfaceMixin {
  List<AppleIDAuthorizationScopes>? scopes;

  @override
  Future<AuthorizationCredentialAppleID> getAppleIDCredential({
    required List<AppleIDAuthorizationScopes> scopes,
    WebAuthenticationOptions? webAuthenticationOptions,
    String? nonce,
    String? state,
  }) async {
    this.scopes = scopes;
    return _credential('token');
  }
}

AuthorizationCredentialAppleID _credential(String? token) {
  return AuthorizationCredentialAppleID(
    userIdentifier: null,
    givenName: null,
    familyName: null,
    authorizationCode: 'code',
    email: null,
    identityToken: token,
    state: null,
  );
}

void main() {
  group('Google', () {
    late MockGoogleSignIn google;
    late MockAccount account;
    late GoogleIdentityService service;

    setUp(() {
      google = MockGoogleSignIn();
      account = MockAccount();
      service = GoogleIdentityService(
        googleSignIn: google,
        iosClientId: 'ios',
        serverClientId: 'server',
      );
      when(
        () => google.initialize(clientId: 'ios', serverClientId: 'server'),
      ).thenAnswer((_) async {});
      when(google.signOut).thenAnswer((_) async {});
    });

    test('names its provider', () {
      expect(service.provider, SignInProvider.google);
    });

    test('gives the token and closes the Google session', () async {
      when(google.authenticate).thenAnswer((_) async => account);
      when(
        () => account.authentication,
      ).thenReturn(const GoogleSignInAuthentication(idToken: 'token'));

      expect(await service.requestIdToken(), 'token');

      verify(google.signOut).called(1);
    });

    test('initializes only once', () async {
      when(google.authenticate).thenAnswer((_) async => account);
      when(
        () => account.authentication,
      ).thenReturn(const GoogleSignInAuthentication(idToken: 'token'));

      await service.requestIdToken();
      await service.requestIdToken();

      verify(
        () => google.initialize(clientId: 'ios', serverClientId: 'server'),
      ).called(1);
    });

    test('waits for the initialization before asking Google', () async {
      final initialized = Completer<void>();
      when(
        () => google.initialize(clientId: 'ios', serverClientId: 'server'),
      ).thenAnswer((_) => initialized.future);
      when(google.authenticate).thenAnswer((_) async => account);
      when(
        () => account.authentication,
      ).thenReturn(const GoogleSignInAuthentication(idToken: 'token'));

      final token = service.requestIdToken();
      await pumpEventQueue();
      verifyNever(google.authenticate);

      initialized.complete();
      expect(await token, 'token');
      verify(google.authenticate).called(1);
    });

    test('a start that fails is tried again at the next sign-in', () async {
      var starts = 0;
      when(
        () => google.initialize(clientId: 'ios', serverClientId: 'server'),
      ).thenAnswer((_) async {
        if (++starts == 1) {
          throw PlatformException(code: 'network');
        }
      });
      when(google.authenticate).thenAnswer((_) async => account);
      when(
        () => account.authentication,
      ).thenReturn(const GoogleSignInAuthentication(idToken: 'token'));

      await expectLater(
        service.requestIdToken(),
        throwsA(isA<SignInFailed>()),
      );
      expect(await service.requestIdToken(), 'token');
      expect(starts, 2);
    });

    test('a closed window is a cancellation', () {
      when(google.authenticate).thenThrow(
        const GoogleSignInException(code: GoogleSignInExceptionCode.canceled),
      );

      expect(service.requestIdToken(), throwsA(isA<SignInCancelled>()));
    });

    test('any other error is a failure', () {
      when(google.authenticate).thenThrow(
        const GoogleSignInException(
          code: GoogleSignInExceptionCode.clientConfigurationError,
        ),
      );

      expect(service.requestIdToken(), throwsA(isA<SignInFailed>()));
    });

    test('a missing token is a failure', () {
      when(google.authenticate).thenAnswer((_) async => account);
      when(
        () => account.authentication,
      ).thenReturn(const GoogleSignInAuthentication(idToken: null));

      expect(service.requestIdToken(), throwsA(isA<SignInFailed>()));
    });
  });

  group('Apple', () {
    AppleIdentityService serviceWith(AppleCredentialRequest request) {
      return AppleIdentityService(requestCredential: request);
    }

    test('names its provider', () {
      expect(AppleIdentityService.real().provider, SignInProvider.apple);
    });

    test('asks Apple for no email and no name', () async {
      final platform = FakeApplePlatform();
      SignInWithApplePlatform.instance = platform;

      final token = await AppleIdentityService.real().requestIdToken();

      expect(token, 'token');
      expect(platform.scopes, isEmpty);
    });

    test('gives the token', () async {
      final service = serviceWith(() async => _credential('token'));

      expect(await service.requestIdToken(), 'token');
    });

    test('a missing token is a failure', () {
      final service = serviceWith(() async => _credential(null));

      expect(service.requestIdToken(), throwsA(isA<SignInFailed>()));
    });

    test('a closed window is a cancellation', () {
      final service = serviceWith(
        () => throw const SignInWithAppleAuthorizationException(
          code: AuthorizationErrorCode.canceled,
          message: '',
        ),
      );

      expect(service.requestIdToken(), throwsA(isA<SignInCancelled>()));
    });

    test('a refused authorization is a failure', () {
      final service = serviceWith(
        () => throw const SignInWithAppleAuthorizationException(
          code: AuthorizationErrorCode.failed,
          message: '',
        ),
      );

      expect(service.requestIdToken(), throwsA(isA<SignInFailed>()));
    });

    test('an unsupported device is a failure', () {
      final service = serviceWith(
        () => throw const SignInWithAppleNotSupportedException(message: ''),
      );

      expect(service.requestIdToken(), throwsA(isA<SignInFailed>()));
    });
  });
}
