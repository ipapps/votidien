import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// From this size on, a text is a title or a figure.
const _titleSize = 22.0;

/// The text size the phone asks for, with two limits, as iOS does for its
/// large titles: ordinary text grows up to twice its size, and a title or a
/// figure, already large, by a third at most. Past that, the screens would
/// have to drop what they show.
class LimitedTextScaler extends TextScaler {
  const LimitedTextScaler(this.phone);

  /// What the phone asks for.
  final TextScaler phone;

  @override
  double scale(double fontSize) {
    final most = fontSize < _titleSize ? 2.0 : 1.3;
    return math.min(phone.scale(fontSize), fontSize * most);
  }

  /// The factor of an ordinary text, for what still asks for a single one.
  @override
  double get textScaleFactor => scale(_ordinarySize) / _ordinarySize;

  static const _ordinarySize = 14.0;

  @override
  bool operator ==(Object other) {
    return other is LimitedTextScaler && other.phone == phone;
  }

  @override
  int get hashCode => Object.hash(LimitedTextScaler, phone);
}

/// Puts [LimitedTextScaler] under every screen of an app.
class LimitedTextScaling extends StatelessWidget {
  const LimitedTextScaling({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final data = MediaQuery.of(context);
    return MediaQuery(
      data: data.copyWith(textScaler: LimitedTextScaler(data.textScaler)),
      child: child,
    );
  }
}
