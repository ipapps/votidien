/// What a voter needs to sign in from a browser, without any widget.
///
/// Everything here is JavaScript, so a phone gets an empty version that says
/// so if it is ever called.
library;

export 'src/apple_window_closed.dart';
export 'src/browser_off.dart' if (dart.library.js_interop) 'src/browser.dart';
