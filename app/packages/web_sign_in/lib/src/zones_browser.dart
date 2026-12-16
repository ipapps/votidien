import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;
import 'package:web_sign_in/src/zone_drawing.dart';

Widget _zone(void Function(web.HTMLElement zone) draw) {
  return HtmlElementView.fromTagName(
    tagName: 'div',
    onElementCreated: (element) => readyZone(element, draw),
  );
}

Widget drawGoogle({
  required String clientId,
  required String nonce,
  required double height,
  required ValueChanged<String> onToken,
}) {
  return _zone(
    (zone) => drawGoogleIn(
      zone,
      clientId: clientId,
      nonce: nonce,
      height: height,
      onToken: onToken,
    ),
  );
}

Widget drawTurnstile({
  required String siteKey,
  required String action,
  required String data,
  required bool compact,
  required ValueChanged<String> onTicket,
  required VoidCallback onFailure,
}) {
  return _zone(
    (zone) => drawTurnstileIn(
      zone,
      siteKey: siteKey,
      action: action,
      data: data,
      compact: compact,
      onTicket: onTicket,
      onFailure: onFailure,
    ),
  );
}
