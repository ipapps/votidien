@TestOn('vm')
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web_sign_in/src/zones_off.dart';

/// What a phone gets: zones that only hold their place.
void main() {
  test('Google leaves its place empty', () {
    final zone = drawGoogle(
      clientId: 'client',
      nonce: 'n-1',
      height: 56,
      onToken: (_) {},
    );

    expect(zone, isA<SizedBox>());
    expect((zone as SizedBox).width, double.infinity);
    expect(zone.height, double.infinity);
  });

  test('Turnstile leaves its place empty', () {
    final zone = drawTurnstile(
      siteKey: 'key',
      action: 'sign-in',
      data: 'd-1',
      compact: false,
      onTicket: (_) {},
      onFailure: () {},
    );

    expect(zone, isA<SizedBox>());
    expect((zone as SizedBox).width, double.infinity);
    expect(zone.height, double.infinity);
  });
}
