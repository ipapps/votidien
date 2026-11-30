import 'package:flutter/material.dart';
import 'package:votidien/ui/core/one_line_name.dart';
import 'package:votidien/ui/core/theme.dart';

/// The drawn pieces of the vote ceremony, flat, in the colours of the app
/// and of plain kraft paper. Nothing official on them: no Marianne, no seal.
const _kraft = Color(0xFFC9B48A);
const _kraftFront = Color(0xFFD6C49B);
const _kraftFold = Color(0xFFB39C6E);
const _kraftFlap = Color(0xFFBBA373);
const _night = Color(0xFF001A70);

const ceremonyBallotSize = Size(150, 160);
const ceremonyEnvelopeSize = Size(190, 120);
const ceremonyBoxSize = Size(220, 140);

/// How far down the front of the envelope starts, leaving the back visible.
const envelopeMouth = 24.0;

/// A white ballot with the name in large letters. A blank vote has a blank
/// ballot: no name at all.
class CeremonyBallot extends StatelessWidget {
  const CeremonyBallot({required this.name, super.key});

  final String? name;

  @override
  Widget build(BuildContext context) {
    final name = this.name;
    return SizedBox.fromSize(
      size: ceremonyBallotSize,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: baroWhite,
          borderRadius: BorderRadius.all(Radius.circular(3)),
        ),
        child: name == null
            ? null
            : Padding(
                padding: const EdgeInsets.all(10),
                child: Center(
                  child: TwoLineName(
                    name,
                    alignment: Alignment.center,
                    style: displayStyle(26, color: baroBlue),
                  ),
                ),
              ),
      ),
    );
  }
}

/// The back of the envelope, behind the ballot.
class EnvelopeBack extends StatelessWidget {
  const EnvelopeBack({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox.fromSize(
      size: ceremonyEnvelopeSize,
      child: const DecoratedBox(
        decoration: BoxDecoration(
          color: _kraft,
          borderRadius: BorderRadius.all(Radius.circular(4)),
        ),
      ),
    );
  }
}

/// The front of the envelope, in front of the ballot, with its folds.
class EnvelopeFront extends StatelessWidget {
  const EnvelopeFront({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: ceremonyEnvelopeSize.width,
      height: ceremonyEnvelopeSize.height - envelopeMouth,
      child: const CustomPaint(painter: _Front()),
    );
  }
}

class _Front extends CustomPainter {
  const _Front();

  @override
  void paint(Canvas canvas, Size size) {
    final body = RRect.fromRectAndCorners(
      Offset.zero & size,
      bottomLeft: const Radius.circular(4),
      bottomRight: const Radius.circular(4),
    );
    canvas.drawRRect(body, Paint()..color = _kraftFront);
    final fold = Paint()
      ..color = _kraftFold
      ..strokeWidth = 2;
    final middle = Offset(size.width / 2, size.height * 0.45);
    canvas
      ..drawLine(Offset(0, size.height), middle, fold)
      ..drawLine(Offset(size.width, size.height), middle, fold);
  }

  @override
  bool shouldRepaint(_Front old) => false;
}

/// The flap of the envelope, drawn from its hinge. [closing] goes from -1,
/// open and pointing up, to 1, closed and folded down.
class EnvelopeFlap extends StatelessWidget {
  const EnvelopeFlap({required this.closing, super.key});

  static const height = 64.0;

  final double closing;

  @override
  Widget build(BuildContext context) {
    return Transform(
      alignment: Alignment.topCenter,
      transform: Matrix4.diagonal3Values(1, closing, 1),
      child: SizedBox(
        width: ceremonyEnvelopeSize.width,
        height: height,
        child: const CustomPaint(painter: _Flap()),
      ),
    );
  }
}

class _Flap extends CustomPainter {
  const _Flap();

  @override
  void paint(Canvas canvas, Size size) {
    final flap = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(flap, Paint()..color = _kraftFlap);
  }

  @override
  bool shouldRepaint(_Flap old) => false;
}

/// A clear ballot box with its slot and its counter.
class CeremonyBox extends StatelessWidget {
  const CeremonyBox({required this.counted, super.key});

  static const slotWidth = 110.0;

  /// From 0 to 1, the « +1 » of the counter popping up.
  final double counted;

  @override
  Widget build(BuildContext context) {
    return SizedBox.fromSize(
      size: ceremonyBoxSize,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: baroWhite.withValues(alpha: 0.12),
                border: Border.all(color: baroWhite, width: 2.5),
                borderRadius: const BorderRadius.all(Radius.circular(6)),
              ),
            ),
          ),
          const Positioned(
            top: -4,
            width: slotWidth,
            height: 8,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: _night,
                borderRadius: BorderRadius.all(Radius.circular(4)),
              ),
            ),
          ),
          Positioned(
            bottom: 18,
            child: Transform.scale(
              scale: counted,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  color: _night,
                  borderRadius: BorderRadius.all(Radius.circular(4)),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 4,
                  ),
                  child: Text('+1', style: displayStyle(22, color: baroWhite)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The « A voté » stamp, slightly askew, like a rubber stamp. The home sets
/// a smaller one in its panel, drawn the same way at any [size].
class CeremonyStamp extends StatelessWidget {
  const CeremonyStamp({this.size = 76, super.key});

  /// The size of its letters; the frame follows.
  final double size;

  @override
  Widget build(BuildContext context) {
    final scale = size / 76;
    return Transform.rotate(
      angle: -0.1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: baroWhite, width: 5 * scale),
          borderRadius: BorderRadius.all(Radius.circular(12 * scale)),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 18 * scale,
            vertical: 4 * scale,
          ),
          child: Text('A voté', style: displayStyle(size, color: baroWhite)),
        ),
      ),
    );
  }
}
