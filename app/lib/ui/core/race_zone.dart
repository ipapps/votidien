import 'dart:math';

import 'package:flutter/material.dart';
import 'package:votidien/ui/core/dashed_line.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/text_scaling.dart';
import 'package:votidien/ui/core/theme.dart';

/// The first two of the first round meet in the duel of the evening.
const raceQualified = 2;

/// The top of a bar at a place. The zone holds the first [zoneRows] bars and
/// pushes the others down; a race without a zone has none. A bar crossing the
/// line crosses it smoothly.
double raceTop(
  double place, {
  required double? zoneRows,
  RaceSizes sizes = const RaceSizes(),
}) {
  if (zoneRows == null) return place * sizes.row;
  final crossed = (place - (zoneRows - 1)).clamp(0.0, 1.0);
  return sizes.caption + place * sizes.row + crossed * raceZoneGap;
}

/// The height of a race of [rows] bars.
double raceHeight(
  int rows, {
  required bool zone,
  RaceSizes sizes = const RaceSizes(),
}) {
  return zone
      ? sizes.caption + sizes.row * rows + raceZoneGap
      : sizes.row * rows;
}

/// A pale band behind the first two, its caption, and a dashed line under it:
/// at a glance, who is in the duel of the evening. A blank vote ahead of one
/// of them sits in the band too, so the band holds [rows] bars.
class QualificationZone extends StatelessWidget {
  const QualificationZone({
    required this.rows,
    this.sizes = const RaceSizes(),
    super.key,
  });

  final double rows;
  final RaceSizes sizes;

  @override
  Widget build(BuildContext context) {
    final height = sizes.caption + sizes.row * rows;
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
          left: raceCaptionInset,
          right: raceCaptionInset,
          height: sizes.caption,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(raceCaption, style: raceCaptionStyle()),
          ),
        ),
        Positioned(
          top: height + raceZoneGap / 2,
          left: 0,
          right: 0,
          height: DashedLine.thickness,
          child: const DashedLine(),
        ),
      ],
    );
  }
}

/// The height of one line of the race, at the usual text size.
const raceRowHeight = 34.0;

/// The caption at the top of the qualification zone, at the usual text size.
const raceZoneCaption = 24.0;

/// The space between the zone and the third bar, where the dashed line runs.
const raceZoneGap = 10.0;

/// The caption of the zone, and how far it stands from its edges.
const raceCaption = 'Qualifiés pour le 2nd tour';
const raceCaptionInset = 8.0;

/// The space between the tip of a bar and its share, and around a name.
const raceGap = 6.0;
const raceInset = 12.0;
const raceNameGap = 10.0;

const _barMargin = 6.0;
const _photoMargin = 2.0;
const _valueWidth = 64.0;

TextStyle raceNameStyle() {
  return bodyStyle(15, weight: FontWeight.w700, color: baroBlue);
}

TextStyle raceValueStyle() => displayStyle(18, color: baroBlue);

TextStyle raceCaptionStyle() {
  return bodyStyle(13, weight: FontWeight.w700, color: baroBlue);
}

/// The sizes of a race, which grow with the text: the line of a bar grows as
/// much as its share, and the bar and the photo with it. With [namesAbove],
/// each name has a line of its own over its bar.
class RaceSizes {
  const RaceSizes({
    this.barLine = raceRowHeight,
    this.value = _valueWidth,
    this.caption = raceZoneCaption,
    this.nameLine = 0,
    this.namesAbove = false,
  });

  /// The sizes at the text size of the phone, for a race [width] wide.
  factory RaceSizes.of(BuildContext context, {required double width}) {
    double grown(String text, TextStyle style, {double? maxWidth}) {
      double height(TextScaler? scaler) {
        return textSize(
          context,
          text,
          style,
          maxWidth: maxWidth ?? double.infinity,
          textScaler: scaler,
        ).height;
      }

      return height(null) - height(TextScaler.noScaling);
    }

    final share = textSize(context, percentText(999), raceValueStyle()).width;
    return RaceSizes(
      barLine: raceRowHeight + grown('0', raceValueStyle()),
      value: max(_valueWidth, share + 8),
      caption:
          raceZoneCaption +
          grown(
            raceCaption,
            raceCaptionStyle(),
            maxWidth: width - 2 * raceCaptionInset,
          ),
      nameLine: textSize(context, 'A', raceNameStyle()).height,
    );
  }

  /// The line of a bar: the bar, the photo at its tip and the share.
  final double barLine;

  /// The room kept for the share after the photo.
  final double value;

  final double caption;

  /// A name on a line of its own.
  final double nameLine;
  final bool namesAbove;

  double get bar => barLine - _barMargin;
  double get photo => barLine - _photoMargin;

  /// The height of one line of the race, its name included.
  double get row => barLine + (namesAbove ? nameLine : 0);

  /// The same sizes, every name over its bar.
  RaceSizes withNamesAbove() {
    return RaceSizes(
      barLine: barLine,
      value: value,
      caption: caption,
      nameLine: nameLine,
      namesAbove: true,
    );
  }
}

/// Whether a name [nameWidth] wide shows whole on the line of its bar, for
/// every length the bar takes from the fill [shortest] to [longest]: in the
/// bar once it is long enough, after a share up to [shareWidth] wide while it
/// is short enough. In between, it would be cut.
bool nameFitsLine({
  required double nameWidth,
  required double shareWidth,
  required double width,
  required double shortest,
  required double longest,
  required RaceSizes sizes,
}) {
  final room = width - sizes.photo / 2 - raceGap - sizes.value;
  double length(double fill) => max(fill * room, sizes.photo / 2);
  final inBarFrom = nameWidth + 2 * raceInset + sizes.photo / 2;
  final afterUpTo =
      width - sizes.photo / 2 - raceGap - shareWidth - raceNameGap - nameWidth;
  final cut =
      afterUpTo < inBarFrom &&
      length(shortest) < inBarFrom &&
      length(longest) > afterUpTo;
  return !cut;
}
