import 'package:flutter/material.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/ui/core/candidate_looks.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/one_line_name.dart';
import 'package:votidien/ui/core/pills.dart';
import 'package:votidien/ui/core/portrait.dart';
import 'package:votidien/ui/core/theme.dart';

/// The height of a rectangle of the duel, the finalist inside.
const duelBlockHeight = 204.0;

const _photo = 72.0;
const _padding = 12.0;

/// How far the badge of the winner goes below the photo, like a ribbon.
const _ribbonDrop = 22.0;

/// One finalist's rectangle, in their look, everything centred: the photo at
/// the top, the badge of the winner across its bottom edge, the name below,
/// and the share at the bottom.
class DuelBlock extends StatelessWidget {
  const DuelBlock({
    required this.candidate,
    required this.look,
    required this.share,
    required this.won,
    super.key,
  });

  final Candidate candidate;
  final CandidateLook look;

  /// In tenths of a percent.
  final int share;

  /// From 0 to 1, how much of the winner's badge shows.
  final double won;

  @override
  Widget build(BuildContext context) {
    final ink = look.takesText ? look.ink : baroBlue;
    return Stack(
      fit: StackFit.expand,
      children: [
        LookBar(look: look, radius: const BorderRadius.all(Radius.circular(8))),
        ClipRect(
          child: Padding(
            padding: const EdgeInsets.all(_padding),
            child: Column(
              children: [
                SizedBox(
                  width: double.infinity,
                  height: _photo + _ribbonDrop,
                  child: Stack(
                    alignment: Alignment.topCenter,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: DecoratedBox(
                          decoration: const BoxDecoration(
                            color: baroWhite,
                            shape: BoxShape.circle,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(3),
                            child: Portrait(
                              candidate: candidate,
                              size: _photo - 6,
                            ),
                          ),
                        ),
                      ),
                      if (won > 0)
                        Positioned(
                          bottom: 0,
                          child: Opacity(
                            opacity: won.clamp(0.0, 1.0),
                            child: TitlePill(label: candidate.elected),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: _OnLook(
                    look: look,
                    child: _Name(name: candidate.name, ink: ink),
                  ),
                ),
                const Spacer(),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: _OnLook(
                    look: look,
                    child: Text(
                      percentText(share),
                      maxLines: 1,
                      style: displayStyle(30, color: ink),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The first name over the family name, centred.
class _Name extends StatelessWidget {
  const _Name({required this.name, required this.ink});

  final String name;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final (first, family) = splitName(name);
    final style = bodyStyle(
      17,
      weight: FontWeight.w700,
      color: ink,
    ).copyWith(height: 1.15);
    return Semantics(
      label: name,
      child: ExcludeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(first, maxLines: 1, softWrap: false, style: style),
            if (family != null)
              Text(family, maxLines: 1, softWrap: false, style: style),
          ],
        ),
      ),
    );
  }
}

/// Stripes would cut through a text: on a striped look, it sits on white.
class _OnLook extends StatelessWidget {
  const _OnLook({required this.look, required this.child});

  final CandidateLook look;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (look.takesText) return child;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: baroWhite,
        borderRadius: BorderRadius.all(Radius.circular(4)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: child,
      ),
    );
  }
}
