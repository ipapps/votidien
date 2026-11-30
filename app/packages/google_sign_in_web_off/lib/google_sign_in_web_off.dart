/// The web part of `google_sign_in` for the website, which never signs in.
///
/// Google's own web part adds `https://accounts.google.com/gsi/client` to the
/// page as soon as it is registered, before any sign-in. This one registers
/// nothing, so the website holds no address of Google at all.
class GoogleSignInWebOff {
  const GoogleSignInWebOff();

  /// Called by the generated plugin registrant of the website.
  static void registerWith(Object registrar) {}
}
