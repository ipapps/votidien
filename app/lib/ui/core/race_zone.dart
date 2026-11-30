import 'dart:math';

import 'package:flutter/material.dart';
import 'package:votidien/ui/core/race_row.dart';
import 'package:votidien/ui/core/theme.dart';

/// The first two of the first round meet in the duel of the evening.
const raceQualified = 2;

/// The caption at the top of the qualification zone.
const raceZoneCaption = 24.0;

/// The space between the zone and the third bar, where the dashed line runs.
const raceZoneGap = 10.0;

const double raceZoneHeight = raceZoneCaption + raceRowHeight * raceQualified;

/// The top of a bar at a place. The zone holds the first [zoneRows] bars and
/// pushes the others down; a race without a zone has none. A bar crossing the
/// line crosses it smoothly.
double raceTop(double place, {required double? zoneRows}) {
  if (zoneRows == null) return place * raceRowHeight;
  final crossed = (place - (zoneRows - 1)).clamp(0.0, 1.0);
  return raceZoneCaption + place * raceRowHeight + crossed * raceZoneGap;
}

/// The height of a race of [rows] bars.
double raceHeight(int rows, {required bool zone}) {
  return zone
      ? raceZoneHeight + raceZoneGap + raceRowHeight * (rows - raceQualified)
      : raceRowHeight * rows;
}

/// A pale band behind the first two, its caption, and a dashed line under it:
/// at a glance, who is in the duel of the evening. A blank vote ahead of one
/// of them sits in the band too, so the band holds [rows] bars.
class QualificationZone extends StatelessWidget {
  const QualificationZone({required this.rows, super.key});

  final double rows;

  @override
  Widget build(BuildContext context) {
    final height = raceZoneCaption + raceRowHeight * rows;
    return Stack(
      children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: height,
          child: const DecoratedBox(
            decoration: BoxDecoration(
              color: baroOff,
              borderRadius: BorderRadius.all(Radius.circular(8)),
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 8,
          right: 8,
          height: raceZoneCaption,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Qualifiés pour le 2nd tour',
              style: bodyStyle(13, weight: FontWeight.w700, color: baroBlue),
            ),
          ),
        ),
        Positioned(
          top: height + raceZoneGap / 2,
          left: 0,
          right: 0,
          height: 1.5,
          child: const CustomPaint(painter: _DashedLine()),
        ),
      ],
    );
  }
}

class _DashedLine extends CustomPainter {
  const _DashedLine();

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
  bool shouldRepaint(_DashedLine old) => false;
}
