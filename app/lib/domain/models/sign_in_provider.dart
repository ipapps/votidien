enum SignInProvider {
  google,
  apple;

  String get label {
    return switch (this) {
      SignInProvider.google => 'Continuer avec Google',
      SignInProvider.apple => 'Continuer avec Apple',
    };
  }
}
