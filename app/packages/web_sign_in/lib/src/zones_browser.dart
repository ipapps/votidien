import 'dart:js_interop';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

/// The one height of the large button of Google, and the widths it accepts.
const _googleHeight = 40;
const _googleMinWidth = 200;
const _googleMaxWidth = 400;

@JS('google.accounts.id.initialize')
external void _googleInit(JSAny config);

@JS('google.accounts.id.renderButton')
external void _googleButton(web.HTMLElement zone, JSAny options);

@JS('turnstile.render')
external JSAny? _turnstileRender(web.HTMLElement zone, JSAny options);

extension type _GoogleAnswer._(JSObject _) implements JSObject {
  external String get credential;
}

/// Flutter creates the element before it joins the page, and both scripts lose
/// what they draw outside it.
Widget _zone(void Function(web.HTMLElement zone) draw) {
  return HtmlElementView.fromTagName(
    tagName: 'div',
    onElementCreated: (element) {
      final zone = element as web.HTMLElement;
      // While it loads, Google draws a first button above the real one: what
      // goes past the zone stays hidden.
      zone.style
        ..display = 'flex'
        ..justifyContent = 'center'
        ..width = '100%'
        ..height = '100%'
        ..overflow = 'hidden';
      void check(num _) {
        if (zone.isConnected) {
          draw(zone);
        } else {
          web.window.requestAnimationFrame(check.toJS);
        }
      }

      web.window.requestAnimationFrame(check.toJS);
    },
  );
}

Widget drawGoogle({
  required String clientId,
  required String nonce,
  required double height,
  required ValueChanged<String> onToken,
}) {
  return _zone((zone) {
    _googleInit(
      {
        'client_id': clientId,
        'nonce': nonce,
        'ux_mode': 'popup',
        'callback': ((_GoogleAnswer answer) {
          if (zone.isConnected) onToken(answer.credential);
        }).toJS,
      }.jsify()!,
    );
    // Google draws one height only, and allows any size that keeps the
    // proportions: its button is drawn small, then enlarged to the height and
    // the width of the zone.
    final width = (zone.clientWidth * _googleHeight / height).round().clamp(
      _googleMinWidth,
      _googleMaxWidth,
    );
    final scale = min(zone.clientWidth / width, height / _googleHeight);
    final button = web.document.createElement('div') as web.HTMLElement;
    button.style
      ..flex = 'none'
      ..width = '${width}px'
      ..height = '${_googleHeight}px'
      ..transform = 'scale($scale)'
      ..transformOrigin = 'top center';
    zone.appendChild(button);
    _googleButton(
      button,
      {
        'type': 'standard',
        'theme': 'outline',
        'size': 'large',
        'text': 'continue_with',
        'shape': 'pill',
        'logo_alignment': 'center',
        'locale': 'fr',
        'width': width,
      }.jsify()!,
    );
  });
}

Widget drawTurnstile({
  required String siteKey,
  required String action,
  required String data,
  required bool compact,
  required ValueChanged<String> onTicket,
  required VoidCallback onFailure,
}) {
  return _zone((zone) {
    _turnstileRender(
      zone,
      {
        'sitekey': siteKey,
        'action': action,
        'cData': data,
        'language': 'fr',
        'theme': 'light',
        'size': compact ? 'compact' : 'flexible',
        'callback': ((String ticket) {
          if (zone.isConnected) onTicket(ticket);
        }).toJS,
        'error-callback': ((JSAny? _) {
          if (zone.isConnected) onFailure();
          // Tells Turnstile that the page deals with it.
          return true;
        }).toJS,
      }.jsify()!,
    );
  });
}
