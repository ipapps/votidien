import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:votidien/ui/core/theme.dart';

/// Seven hues validated for colour blindness on white, none of them a party's,
/// and without the red the app keeps for what happens now.
const _hues = [
  Color(0xFF2A78D6),
  Color(0xFFEB6834),
  Color(0xFF1BAF7A),
  Color(0xFFEDA100),
  Color(0xFFE87BA4),
  Color(0xFF008300),
  Color(0xFF6250D6),
];

/// How far a light fill goes towards white.
const _lightness = 0.55;

/// Seven hues, each plain, light or striped: 21 looks, one per candidate.
enum LookFill { plain, light, striped }

/// How a candidate shows in the charts. It follows their place in the
/// published list, so never their rank, and stays the same on every screen.
class CandidateLook {
  const CandidateLook({required this.hue, required this.fill});

  final Color hue;
  final LookFill fill;

  Color get tint => Color.lerp(hue, baroWhite, _lightness) ?? hue;

  /// The colour that reads best on the bar: white or the dark blue.
  Color get ink {
    final ground = fill == LookFill.light ? tint : hue;
    return _contrast(baroWhite, ground) >= _contrast(baroBlue, ground)
        ? baroWhite
        : baroBlue;
  }

  /// A name fits on the bar unless the stripes would cut through it.
  bool get takesText => fill != LookFill.striped;

  /// A line in a chart: plain, dashed, or dotted, always in the full hue.
  List<int>? get dash => switch (fill) {
    LookFill.plain => null,
    LookFill.light => const [6, 4],
    LookFill.striped => const [2, 3],
  };
}

/// The blank vote in the race: a neutral grey, no candidate's hue.
const blankLook = CandidateLook(
  hue: Color(0xFFBCC3D3),
  fill: LookFill.plain,
);

/// The look of the candidate at this place in the published list.
CandidateLook lookAt(int place) {
  return CandidateLook(
    hue: _hues[place % _hues.length],
    fill: LookFill.values[(place ~/ _hues.length) % LookFill.values.length],
  );
}

/// Every candidate's look, from the order of the published list.
Map<String, CandidateLook> looksOf(Iterable<String> ids) {
  return {for (final (place, id) in ids.indexed) id: lookAt(place)};
}

double _contrast(Color a, Color b) {
  final (x, y) = (a.computeLuminance(), b.computeLuminance());
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

/// A bar in a candidate's look, its end rounded unless told otherwise.
class LookBar extends StatelessWidget {
  const LookBar({required this.look, this.radius = _end, super.key});

  static const _end = BorderRadius.horizontal(right: Radius.circular(4));

  final CandidateLook look;
  final BorderRadius radius;

  @override
  Widget build(BuildContext context) {
    return switch (look.fill) {
      LookFill.plain => DecoratedBox(
        decoration: BoxDecoration(color: look.hue, borderRadius: radius),
      ),
      LookFill.light => DecoratedBox(
        decoration: BoxDecoration(color: look.tint, borderRadius: radius),
      ),
      LookFill.striped => ClipRRect(
        borderRadius: radius,
        child: CustomPaint(painter: _Stripes(look)),
      ),
    };
  }
}

/// Diagonal stripes of the hue on its tint.
class _Stripes extends CustomPainter {
  const _Stripes(this.look);

  static const _step = 8.0;

  final CandidateLook look;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = look.tint);
    final stripe = Paint()
      ..color = look.hue
      ..strokeWidth = _step / 2;
    for (var x = -size.height; x < size.width; x += _step) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height, 0),
        stripe,
      );
    }
  }

  @override
  bool shouldRepaint(_Stripes old) {
    return old.look.hue != look.hue || old.look.fill != look.fill;
  }
}
