@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter_test/flutter_test.dart';
import 'package:web/web.dart' as web;
import 'package:web_sign_in/src/zone_drawing.dart';

import '../page.dart';

/// A zone of [width] in the page.
web.HTMLElement zoneOf(double width) {
  final zone = web.HTMLDivElement();
  zone.style
    ..width = '${width}px'
    ..height = '56px';
  web.document.body!.append(zone);
  addTearDown(() => leavePage(zone));
  return zone;
}

void main() {
  setUp(() {
    runInPage('''
      window.seen = {};
      window.google = {accounts: {id: {
        initialize: function (config) { window.seen.google = config; },
        renderButton: function (button, options) {
          window.seen.button = button;
          window.seen.options = options;
        }
      }}};
      window.turnstile = {render: function (zone, options) {
        window.seen.zone = zone;
        window.seen.turnstile = options;
        return 'widget';
      }};
    ''');
  });

  test('a zone hides what goes past it, and centers the button', () {
    final zone = web.HTMLDivElement();

    readyZone(zone, (_) {});

    expect(zone.style.display, 'flex');
    expect(zone.style.justifyContent, 'center');
    expect(zone.style.width, '100%');
    expect(zone.style.height, '100%');
    expect(zone.style.overflow, 'hidden');
  });

  group('a zone is drawn', () {
    test('once it joins the page, and once only', () async {
      final zone = web.HTMLDivElement();
      final drawn = <web.HTMLElement>[];

      readyZone(zone, drawn.add);
      await nextFrame();
      await nextFrame();
      expect(drawn, isEmpty);

      web.document.body!.append(zone);
      addTearDown(() => leavePage(zone));
      await nextFrame();
      await nextFrame();
      await nextFrame();
      expect(drawn, [zone]);
    });

    test('at the next frame when it is already there', () async {
      final zone = zoneOf(300);
      final drawn = <web.HTMLElement>[];

      readyZone(zone, drawn.add);
      expect(drawn, isEmpty);
      await nextFrame();
      await nextFrame();
      expect(drawn, [zone]);
    });
  });

  group('Google', () {
    late List<String> tokens;

    setUp(() => tokens = []);

    void draw(web.HTMLElement zone, {double height = 56}) {
      drawGoogleIn(
        zone,
        clientId: 'client.apps.googleusercontent.com',
        nonce: 'n-1',
        height: height,
        onToken: tokens.add,
      );
    }

    JSObject config() => seen.getProperty<JSObject>('google'.toJS);

    web.HTMLElement button() =>
        seen.getProperty<web.HTMLElement>('button'.toJS);

    test('is asked in a window, with the nonce', () {
      draw(zoneOf(300));

      expect(
        config().getProperty<JSString>('client_id'.toJS).toDart,
        'client.apps.googleusercontent.com',
      );
      expect(config().getProperty<JSString>('nonce'.toJS).toDart, 'n-1');
      expect(config().getProperty<JSString>('ux_mode'.toJS).toDart, 'popup');
    });

    test('gives its token while the zone is in the page', () {
      final zone = zoneOf(300);
      draw(zone);

      callBack(config(), 'callback', {'credential': 'jeton'}.jsify());
      zone.remove();
      callBack(config(), 'callback', {'credential': 'tard'}.jsify());

      expect(tokens, ['jeton']);
    });

    test('draws its large pill, in French, in the zone', () {
      final zone = zoneOf(300);
      draw(zone);

      expect(button().parentElement, zone);
      final options = seenValue('options')! as Map<Object?, Object?>;
      expect(options, {
        'type': 'standard',
        'theme': 'outline',
        'size': 'large',
        'text': 'continue_with',
        'shape': 'pill',
        'logo_alignment': 'center',
        'locale': 'fr',
        'width': 214,
      });
    });

    test('is drawn at its own height, then enlarged to the zone', () {
      draw(zoneOf(300));

      final style = button().style;
      expect(style.flex, '0 0 auto');
      expect(style.width, '214px');
      expect(style.height, '40px');
      expect(style.transform, 'scale(1.4)');
      expect(style.transformOrigin, 'center top');
    });

    test('a narrow zone takes the narrowest button, made smaller', () {
      draw(zoneOf(100), height: 40);

      expect(button().style.width, '200px');
      expect(button().style.transform, 'scale(0.5)');
    });

    test('a wide zone takes the widest button, at its height', () {
      draw(zoneOf(1000), height: 40);

      expect(button().style.width, '400px');
      expect(button().style.transform, 'scale(1)');
    });
  });

  group('Turnstile', () {
    late List<String> tickets;
    late int failures;

    setUp(() {
      tickets = [];
      failures = 0;
    });

    void draw(web.HTMLElement zone, {bool compact = false}) {
      drawTurnstileIn(
        zone,
        siteKey: '0x4AAA',
        action: 'sign-in',
        data: 'd-1',
        compact: compact,
        onTicket: tickets.add,
        onFailure: () => failures++,
      );
    }

    JSObject options() => seen.getProperty<JSObject>('turnstile'.toJS);

    String option(String name) {
      return options().getProperty<JSString>(name.toJS).toDart;
    }

    test('draws in the zone, in French, with the data of the sign-in', () {
      final zone = zoneOf(300);
      draw(zone);

      expect(seen.getProperty<web.HTMLElement>('zone'.toJS), zone);
      expect(option('sitekey'), '0x4AAA');
      expect(option('action'), 'sign-in');
      expect(option('cData'), 'd-1');
      expect(option('language'), 'fr');
      expect(option('theme'), 'light');
      expect(option('size'), 'flexible');
    });

    test('takes its compact form when asked', () {
      draw(zoneOf(200), compact: true);

      expect(option('size'), 'compact');
    });

    test('gives its ticket while the zone is in the page', () {
      final zone = zoneOf(300);
      draw(zone);

      callBack(options(), 'callback', 'ticket'.toJS);
      zone.remove();
      callBack(options(), 'callback', 'tard'.toJS);

      expect(tickets, ['ticket']);
    });

    test('says a failure while the zone is in the page, and handles it', () {
      final zone = zoneOf(300);
      draw(zone);

      final handled = callBack(options(), 'error-callback', '600010'.toJS);
      expect(failures, 1);
      zone.remove();
      final handledLate = callBack(options(), 'error-callback');

      expect(failures, 1);
      expect(handled.dartify(), isTrue);
      expect(handledLate.dartify(), isTrue);
    });
  });
}
