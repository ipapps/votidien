import 'dart:math';

import 'package:flutter/material.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/ui/core/candidate_looks.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/portrait.dart';
import 'package:votidien/ui/core/theme.dart';

/// The height of one line of the race.
const raceRowHeight = 34.0;

const _barHeight = 28.0;
const _photo = 32.0;
const _gap = 6.0;
const _valueWidth = 64.0;
const _inset = 12.0;
const _nameGap = 10.0;

/// One candidate in the race: a thick bar in their look, the photo at its tip,
/// the share right after. The name sits in the bar when it fits and the look
/// allows it, after the share otherwise. The blank vote has no candidate, and
/// a ballot box stands for the photo.
class RaceRow extends StatelessWidget {
  const RaceRow({
    required this.name,
    required this.candidate,
    required this.look,
    required this.share,
    required this.fill,
    super.key,
  });

  final String name;
  final Candidate? candidate;
  final CandidateLook look;

  /// In tenths of a percent, between two evenings while the race plays.
  final double share;

  /// The length of the bar, 1 for the leader of the moment.
  final double fill;

  @override
  Widget build(BuildContext context) {
    final nameStyle = bodyStyle(15, weight: FontWeight.w700, color: baroBlue);
    final valueStyle = displayStyle(18, color: baroBlue);
    final value = percentText(share.round());
    return LayoutBuilder(
      builder: (context, constraints) {
        final room = constraints.maxWidth - _photo / 2 - _gap - _valueWidth;
        final length = max(fill * room, _photo / 2);
        final nameWidth = _width(context, name, nameStyle);
        final fitsInBar = nameWidth + 2 * _inset + _photo / 2 <= length;
        final valueLeft = length + _photo / 2 + _gap;
        final nameLeft =
            valueLeft + _width(context, value, valueStyle) + _nameGap;
        final fitsAfter = nameWidth <= constraints.maxWidth - nameLeft;
        // Stripes would cut through a name, so it goes after the share, or on
        // a white label in the bar when a long bar leaves no room after it.
        final inside = fitsInBar && (look.takesText || !fitsAfter);
        final onLabel = inside && !look.takesText;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              top: (raceRowHeight - _barHeight) / 2,
              width: length,
              height: _barHeight,
              child: LookBar(look: look),
            ),
            if (inside)
              _Label(
                left: _inset,
                width: length - _inset - _photo / 2,
                child: onLabel
                    ? DecoratedBox(
                        decoration: const BoxDecoration(
                          color: baroWhite,
                          borderRadius: BorderRadius.all(Radius.circular(4)),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Text(name, maxLines: 1, style: nameStyle),
                        ),
                      )
                    : Text(
                        name,
                        maxLines: 1,
                        style: nameStyle.copyWith(color: look.ink),
                      ),
              ),
            Positioned(
              left: length - _photo / 2,
              top: (raceRowHeight - _photo) / 2,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  color: baroWhite,
                  shape: BoxShape.circle,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: switch (candidate) {
                    final candidate? => Portrait(
                      candidate: candidate,
                      size: _photo - 4,
                    ),
                    null => const _BallotBox(),
                  },
                ),
              ),
            ),
            _Label(
              left: valueLeft,
              width: _valueWidth,
              child: Text(value, maxLines: 1, style: valueStyle),
            ),
            if (!inside)
              _Label(
                left: nameLeft,
                width: max(constraints.maxWidth - nameLeft, 0),
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: nameStyle,
                ),
              ),
          ],
        );
      },
    );
  }

  /// Measures [text] as it is drawn, with the style it inherits.
  double _width(BuildContext context, String text, TextStyle style) {
    final drawn = DefaultTextStyle.of(context).style.merge(style);
    final painter = TextPainter(
      text: TextSpan(text: text, style: drawn),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }
}

/// The tip of the blank vote's bar, where a candidate has their photo.
class _BallotBox extends StatelessWidget {
  const _BallotBox();

  @override
  Widget build(BuildContext context) {
    return const SizedBox.square(
      dimension: _photo - 4,
      child: DecoratedBox(
        decoration: BoxDecoration(color: baroOff, shape: BoxShape.circle),
        child: Icon(Icons.how_to_vote_outlined, size: 16, color: baroBlue),
      ),
    );
  }
}

/// A text centred on the height of the line.
class _Label extends StatelessWidget {
  const _Label({required this.left, required this.width, required this.child});

  final double left;
  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: left,
      top: 0,
      bottom: 0,
      width: width,
      child: Align(alignment: Alignment.centerLeft, child: child),
    );
  }
}
