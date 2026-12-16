import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/sign_in_provider.dart';
import 'package:votidien/domain/models/web_sign_in.dart';

import '../../helpers/equality.dart';

void main() {
  test('each field tells two offers apart', () {
    const base = WebSignInOffer(
      challenge: 'abc',
      googleClientId: 'client',
      providers: SignInProvider.values,
    );

    expectEachFieldCounts(base, const [
      WebSignInOffer(
        challenge: 'def',
        googleClientId: 'client',
        providers: SignInProvider.values,
      ),
      WebSignInOffer(
        challenge: 'abc',
        googleClientId: 'other',
        providers: SignInProvider.values,
      ),
      WebSignInOffer(
        challenge: 'abc',
        googleClientId: 'client',
        providers: [SignInProvider.google],
      ),
    ]);
  });

  test('each field tells two checks apart', () {
    expectEachFieldCounts(
      const WebCheck(siteKey: 'key', proof: 'proof'),
      const [
        WebCheck(siteKey: 'other', proof: 'proof'),
        WebCheck(siteKey: 'key', proof: 'other'),
      ],
    );
  });
}
