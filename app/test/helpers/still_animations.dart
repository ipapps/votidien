import 'package:flutter/material.dart';

/// Asks for less motion, as a phone can: the live dot stays still and the
/// replay of the first round shows its last evening, so a test can settle.
Widget stillAnimations(BuildContext context, Widget? child) {
  return MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: true),
    child: child ?? const SizedBox.shrink(),
  );
}
