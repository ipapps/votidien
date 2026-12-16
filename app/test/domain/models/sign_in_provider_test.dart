import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/sign_in_provider.dart';

void main() {
  test('each way to sign in names its account', () {
    expect(SignInProvider.google.label, 'Continuer avec Google');
    expect(SignInProvider.apple.label, 'Continuer avec Apple');
  });
}
