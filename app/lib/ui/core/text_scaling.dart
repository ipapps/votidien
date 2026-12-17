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

/// The size of [text] as it is drawn here: in the style it inherits merged
/// with [style], at the text size of the phone or at [textScaler], on as many
/// lines as [maxWidth] makes it take. A layout that must leave room for a
/// text asks it.
Size textSize(
  BuildContext context,
  String text,
  TextStyle style, {
  double maxWidth = double.infinity,
  TextScaler? textScaler,
}) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: DefaultTextStyle.of(context).style.merge(style),
    ),
    textDirection: TextDirection.ltr,
    textScaler: textScaler ?? MediaQuery.textScalerOf(context),
    textWidthBasis: TextWidthBasis.longestLine,
  )..layout(maxWidth: maxWidth);
  final size = painter.size;
  painter.dispose();
  return size;
}

/// A large [text] on as many lines as it needs, whose longest word, too wide
/// for a line, makes it smaller rather than breaks in two.
class WholeWordsText extends StatelessWidget {
  const WholeWordsText(this.text, {required this.style, super.key});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final widest = text
            .split(' ')
            .map((word) => textSize(context, word, style).width)
            .fold<double>(0, math.max);
        final fontSize = style.fontSize ?? 14;
        final asked = MediaQuery.textScalerOf(context).scale(fontSize);
        final room = constraints.maxWidth / widest;
        return Text(
          text,
          style: style,
          textScaler: TextScaler.linear(
            asked / fontSize * math.min(1, room),
          ),
        );
      },
    );
  }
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
