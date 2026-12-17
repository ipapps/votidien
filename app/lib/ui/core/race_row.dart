import 'dart:math';

import 'package:flutter/material.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/ui/core/candidate_looks.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/portrait.dart';
import 'package:votidien/ui/core/race_zone.dart';
import 'package:votidien/ui/core/text_scaling.dart';
import 'package:votidien/ui/core/theme.dart';

/// One candidate in the race: a thick bar in their look, the photo at its tip,
/// the share right after. The name sits in the bar when it fits and the look
/// allows it, after the share otherwise, or over the bar when [sizes] puts
/// every name there. The blank vote has no candidate, and a ballot box stands
/// for the photo.
class RaceRow extends StatelessWidget {
  const RaceRow({
    required this.name,
    required this.candidate,
    required this.look,
    required this.share,
    required this.fill,
    this.sizes = const RaceSizes(),
    super.key,
  });

  final String name;
  final Candidate? candidate;
  final CandidateLook look;

  /// In tenths of a percent, between two evenings while the race plays.
  final double share;

  /// The length of the bar, 1 for the leader of the moment.
  final double fill;

  final RaceSizes sizes;

  @override
  Widget build(BuildContext context) {
    final nameStyle = raceNameStyle();
    final valueStyle = raceValueStyle();
    final value = percentText(share.round());
    final top = sizes.namesAbove ? sizes.nameLine : 0.0;
    final photo = sizes.photo;
    return LayoutBuilder(
      builder: (context, constraints) {
        final room = constraints.maxWidth - photo / 2 - raceGap - sizes.value;
        final length = max(fill * room, photo / 2);
        final nameWidth = textSize(context, name, nameStyle).width;
        final fitsInBar = nameWidth + 2 * raceInset + photo / 2 <= length;
        final valueLeft = length + photo / 2 + raceGap;
        final nameLeft =
            valueLeft +
            textSize(context, value, valueStyle).width +
            raceNameGap;
        final fitsAfter = nameWidth <= constraints.maxWidth - nameLeft;
        // Stripes would cut through a name, so it goes after the share, or on
        // a white label in the bar when a long bar leaves no room after it.
        final inside =
            !sizes.namesAbove && fitsInBar && (look.takesText || !fitsAfter);
        final onLabel = inside && !look.takesText;
        Widget label({
          required double left,
          required double width,
          required Widget child,
        }) {
          return _Label(
            left: left,
            top: top,
            width: width,
            height: sizes.barLine,
            child: child,
          );
        }

        return Stack(
          clipBehavior: Clip.none,
          children: [
            if (sizes.namesAbove)
              Positioned(
                left: 0,
                top: 0,
                right: 0,
                height: sizes.nameLine,
                // A name wider than the whole line shrinks rather than breaks.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(name, maxLines: 1, style: nameStyle),
                ),
              ),
            Positioned(
              left: 0,
              top: top + (sizes.barLine - sizes.bar) / 2,
              width: length,
              height: sizes.bar,
              child: LookBar(look: look),
            ),
            if (inside)
              label(
                left: raceInset,
                width: length - raceInset - photo / 2,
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
              left: length - photo / 2,
              top: top + (sizes.barLine - photo) / 2,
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
                      size: photo - 4,
                    ),
                    null => _BallotBox(size: photo - 4),
                  },
                ),
              ),
            ),
            label(
              left: valueLeft,
              width: sizes.value,
              child: Text(value, maxLines: 1, style: valueStyle),
            ),
            if (!inside && !sizes.namesAbove)
              label(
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
}

/// The tip of the blank vote's bar, where a candidate has their photo.
class _BallotBox extends StatelessWidget {
  const _BallotBox({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: const BoxDecoration(color: baroOff, shape: BoxShape.circle),
        child: Icon(
          Icons.how_to_vote_outlined,
          size: size / 28 * 16,
          color: baroBlue,
        ),
      ),
    );
  }
}

/// A text centred on the height of the line of the bar.
class _Label extends StatelessWidget {
  const _Label({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    required this.child,
  });

  final double left;
  final double top;
  final double width;
  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: left,
      top: top,
      width: width,
      height: height,
      child: Align(alignment: Alignment.centerLeft, child: child),
    );
  }
}
