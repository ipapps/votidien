/// The two zones that Google and Cloudflare draw inside the page. Their rules
/// refuse any copy, so their own HTML shows through Flutter.
library;

import 'package:flutter/widgets.dart';
import 'package:web_sign_in/src/zones_off.dart'
    if (dart.library.js_interop) 'package:web_sign_in/src/zones_browser.dart';

/// Below this width, Turnstile only fits in its compact form.
const _turnstileMinWidth = 300.0;

/// The button of Google. Its script must already be there.
class GoogleZone extends StatelessWidget {
  const GoogleZone({
    required this.clientId,
    required this.nonce,
    required this.height,
    required this.onToken,
    super.key,
  });

  final String clientId;

  /// Comes back inside the token, which then serves this sign-in alone.
  final String nonce;

  /// The height of the other buttons of the page. The width is theirs too.
  final double height;
  final ValueChanged<String> onToken;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SizedBox(
          width: constraints.maxWidth,
          height: height,
          // Another nonce needs another button, and so does another width.
          child: KeyedSubtree(
            key: ValueKey((nonce, constraints.maxWidth)),
            child: drawGoogle(
              clientId: clientId,
              nonce: nonce,
              height: height,
              onToken: onToken,
            ),
          ),
        );
      },
    );
  }
}

/// The check of Cloudflare Turnstile. Its script must already be there.
class TurnstileZone extends StatelessWidget {
  const TurnstileZone({
    required this.siteKey,
    required this.action,
    required this.data,
    required this.onTicket,
    required this.onFailure,
    super.key,
  });

  final String siteKey;
  final String action;

  /// Comes back with the ticket, which then serves this sign-in alone.
  final String data;
  final ValueChanged<String> onTicket;
  final VoidCallback onFailure;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < _turnstileMinWidth;
        return SizedBox(
          height: compact ? 140 : 65,
          child: KeyedSubtree(
            key: ValueKey(data),
            child: drawTurnstile(
              siteKey: siteKey,
              action: action,
              data: data,
              compact: compact,
              onTicket: onTicket,
              onFailure: onFailure,
            ),
          ),
        );
      },
    );
  }
}
