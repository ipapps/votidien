import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:votidien/ui/core/ceremony_parts.dart';

/// The whole ceremony, in milliseconds: every step below is placed on it.
const _total = 3700;
const _duration = Duration(milliseconds: _total);

/// The scene, scaled to fit the screen.
const _scene = Size(300, 400);

const _envelopeTop = 120.0;
const _boxTop = 260.0;

/// The ballot at rest, above the envelope, then deep in it.
const _ballotAbove = 0.0;
const double _ballotInside = _envelopeTop + 6;

/// How far the envelope falls, to pass the slot of the box.
const _fall = 132.0;
const _fallScale = 0.7;

/// The ballot shows alone for a moment, so the name can be read, and the box
/// stays a moment with its « +1 » before the stamp.
const _ballotIn = Interval(0, 468 / _total, curve: Curves.easeOutCubic);
const _envelopeIn = Interval(
  812 / _total,
  1228 / _total,
  curve: Curves.easeOutCubic,
);
const _boxIn = Interval(
  1280 / _total,
  1748 / _total,
  curve: Curves.easeOutCubic,
);
const _ballotDown = Interval(
  1176 / _total,
  1592 / _total,
  curve: Curves.easeInOutCubic,
);
const _flapClose = Interval(1592 / _total, 1852 / _total, curve: Curves.easeIn);
const _drop = Interval(1904 / _total, 2424 / _total, curve: Curves.easeInCubic);
const _count = Interval(
  2424 / _total,
  2580 / _total,
  curve: Curves.easeOutBack,
);
const _sceneOut = Interval(3180 / _total, 3388 / _total);
const _stampIn = Interval(
  3232 / _total,
  1,
  curve: Curves.easeOutBack,
);

/// The moments the phone answers with a small shock.
const double _landing = 2424 / _total;
const double _stamping = 3336 / _total;

/// The vote, played as at a polling station: the ballot goes into its
/// envelope, the envelope into the box, and « A voté » is stamped. A tap
/// skips to the end, and a phone that asks for less motion only sees the
/// stamp. Purely visual state, so it stays in this widget.
class BallotCeremony extends StatefulWidget {
  const BallotCeremony({required this.name, super.key});

  /// None for a blank vote: the ballot stays blank.
  final String? name;

  @override
  State<BallotCeremony> createState() => _BallotCeremonyState();
}

class _BallotCeremonyState extends State<BallotCeremony>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _duration,
  )..addListener(_shake);
  double _last = 0;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _skip();
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _skip() {
    _last = 1;
    _controller.value = 1;
  }

  /// A skipped ceremony stays silent: only a played one shakes the phone.
  void _shake() {
    final value = _controller.value;
    if (_last < _landing && value >= _landing) {
      unawaited(HapticFeedback.mediumImpact());
    }
    if (_last < _stamping && value >= _stamping) {
      unawaited(HapticFeedback.heavyImpact());
    }
    _last = value;
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'A voté',
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _skip,
          child: FittedBox(
            child: SizedBox.fromSize(
              size: _scene,
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) => _frame(_controller.value),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _frame(double t) {
    double at(Interval interval) => interval.transform(t);
    final fading = 1 - _sceneOut.transform(t);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Opacity(
          opacity: fading,
          child: Stack(
            children: [
              Positioned(
                left: (_scene.width - ceremonyBoxSize.width) / 2,
                top: _boxTop + 40 * (1 - at(_boxIn)),
                child: Opacity(
                  opacity: at(_boxIn),
                  child: CeremonyBox(counted: at(_count)),
                ),
              ),
              Positioned.fill(
                child: ClipRect(
                  clipper: const _AboveSlot(),
                  child: _envelope(t),
                ),
              ),
            ],
          ),
        ),
        Center(
          child: Opacity(
            opacity: at(_stampIn).clamp(0.0, 1.0),
            child: Transform.scale(
              scale: 1.8 - 0.8 * at(_stampIn),
              child: const CeremonyStamp(),
            ),
          ),
        ),
      ],
    );
  }

  /// The envelope with the ballot in it, falling into the box together.
  Widget _envelope(double t) {
    double at(Interval interval) => interval.transform(t);
    final ballotTop =
        _scene.height +
        (_ballotAbove - _scene.height) * at(_ballotIn) +
        (_ballotInside - _ballotAbove) * at(_ballotDown);
    final closing = -1 + 2 * at(_flapClose);
    final envelopeLeft = (_scene.width - ceremonyEnvelopeSize.width) / 2;
    final envelopeTop = _envelopeTop + 220 * (1 - at(_envelopeIn));
    final flap = Positioned(
      left: envelopeLeft,
      top: envelopeTop,
      child: EnvelopeFlap(closing: closing),
    );
    final dropping = at(_drop);
    return Transform(
      alignment: Alignment(
        0,
        (_envelopeTop + ceremonyEnvelopeSize.height / 2) / _scene.height * 2 -
            1,
      ),
      transform: Matrix4.translationValues(0, _fall * dropping, 0)
        ..scaleByDouble(
          1 - (1 - _fallScale) * dropping,
          1 - (1 - _fallScale) * dropping,
          1,
          1,
        ),
      child: Opacity(
        opacity: at(_envelopeIn) > 0 || at(_ballotIn) > 0 ? 1 : 0,
        child: Stack(
          children: [
            Positioned(
              left: envelopeLeft,
              top: envelopeTop,
              child: const EnvelopeBack(),
            ),
            if (closing < 0) flap,
            Positioned.fill(
              child: ClipRect(
                clipper: _Above(envelopeTop + ceremonyEnvelopeSize.height),
                child: Stack(
                  children: [
                    Positioned(
                      left: (_scene.width - ceremonyBallotSize.width) / 2,
                      top: ballotTop,
                      child: CeremonyBallot(name: widget.name),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              left: envelopeLeft,
              top: envelopeTop + envelopeMouth,
              child: const EnvelopeFront(),
            ),
            if (closing >= 0) flap,
          ],
        ),
      ),
    );
  }
}

/// What falls into the box disappears at its slot.
class _AboveSlot extends CustomClipper<Rect> {
  const _AboveSlot();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-200, -400, size.width + 200, _boxTop);

  @override
  bool shouldReclip(_AboveSlot old) => false;
}

/// A ballot deep in the envelope does not show below it.
class _Above extends CustomClipper<Rect> {
  const _Above(this.bottom);

  final double bottom;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-200, -400, size.width + 200, bottom);

  @override
  bool shouldReclip(_Above old) => old.bottom != bottom;
}
