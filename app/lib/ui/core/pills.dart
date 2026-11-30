import 'package:flutter/material.dart';
import 'package:votidien/ui/core/theme.dart';

/// The white label of the blue panel, with its red dot while a round is open.
class StatusPill extends StatelessWidget {
  const StatusPill({required this.label, this.live = false, super.key});

  final String label;
  final bool live;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const ShapeDecoration(
        color: baroWhite,
        shape: StadiumBorder(),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (live) ...[
              const LiveDot(),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                label,
                style: bodyStyle(15, weight: FontWeight.w700, color: baroBlue),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The red label of the evening: « Présidente du jour ».
class TitlePill extends StatelessWidget {
  const TitlePill({required this.label, super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const ShapeDecoration(color: baroRed, shape: StadiumBorder()),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Text(
          label,
          style: bodyStyle(15, weight: FontWeight.w700, color: baroWhite),
        ),
      ),
    );
  }
}

/// The red dot of a round in progress. It breathes slowly, like the light of a
/// live broadcast, and stays still when the phone asks for less motion.
class LiveDot extends StatefulWidget {
  const LiveDot({super.key});

  @override
  State<LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<LiveDot> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  late final Animation<double> _opacity = Tween<double>(
    begin: 1,
    end: 0.25,
  ).chain(CurveTween(curve: Curves.easeInOut)).animate(_controller);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller
        ..stop()
        ..value = 0;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: const SizedBox.square(
        dimension: 8,
        child: DecoratedBox(
          decoration: BoxDecoration(color: baroRed, shape: BoxShape.circle),
        ),
      ),
    );
  }
}
