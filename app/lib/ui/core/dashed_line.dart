import 'dart:math';

import 'package:flutter/material.dart';
import 'package:votidien/ui/core/theme.dart';

/// A thin dashed line across the whole width, that sets a group apart: the
/// qualified of the race, or the last vote on the ballot.
class DashedLine extends StatelessWidget {
  const DashedLine({super.key});

  static const thickness = 1.5;

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: double.infinity,
      height: thickness,
      child: CustomPaint(painter: _DashedPainter()),
    );
  }
}

class _DashedPainter extends CustomPainter {
  const _DashedPainter();

  static const _dash = 6.0;
  static const _space = 4.0;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = baroBlueLight
      ..strokeWidth = size.height;
    final y = size.height / 2;
    for (var x = 0.0; x < size.width; x += _dash + _space) {
      canvas.drawLine(
        Offset(x, y),
        Offset(min(x + _dash, size.width), y),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DashedPainter old) => false;
}
