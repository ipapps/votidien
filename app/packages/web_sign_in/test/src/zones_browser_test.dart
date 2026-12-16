@TestOn('browser')
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web_sign_in/src/zones_browser.dart';

/// A test never puts the element of a zone in the page: what is drawn there is
/// tested on the element itself, with the zone drawing.
void main() {
  Object? tagOf(Widget zone) {
    return switch ((zone as HtmlElementView).creationParams) {
      {'tagName': final Object tag} => tag,
      _ => null,
    };
  }

  test('Google draws in a plain block of the page', () {
    expect(
      tagOf(
        drawGoogle(
          clientId: 'client',
          nonce: 'n-1',
          height: 56,
          onToken: (_) {},
        ),
      ),
      'div',
    );
  });

  test('Turnstile draws in a plain block of the page', () {
    expect(
      tagOf(
        drawTurnstile(
          siteKey: 'key',
          action: 'sign-in',
          data: 'd-1',
          compact: false,
          onTicket: (_) {},
          onFailure: () {},
        ),
      ),
      'div',
    );
  });
}
