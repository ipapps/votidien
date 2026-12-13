import 'package:flutter/widgets.dart';

/// Outside a browser the zones stay empty.
Widget drawGoogle({
  required String clientId,
  required String nonce,
  required double height,
  required ValueChanged<String> onToken,
}) {
  return const SizedBox.expand();
}

Widget drawTurnstile({
  required String siteKey,
  required String action,
  required String data,
  required bool compact,
  required ValueChanged<String> onTicket,
  required VoidCallback onFailure,
}) {
  return const SizedBox.expand();
}
