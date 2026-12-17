import 'dart:async';

import 'package:flutter/material.dart';
import 'package:votidien/ui/core/french_format.dart';

/// Anton has no tabular figures and its « 1 » is narrower than the others, so
/// each digit gets the width of the widest one, in ems.
const double _digitWidth = 1012 / 2048;

/// Counts down to a deadline. The seconds are purely visual state, so they
/// stay in this widget and out of the Blocs.
class Countdown extends StatefulWidget {
  const Countdown({
    required this.deadline,
    required this.style,
    this.now = DateTime.now,
    super.key,
  });

  /// In the clock of this phone.
  final DateTime deadline;
  final TextStyle style;
  final DateTime Function() now;

  @override
  State<Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<Countdown> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = countdownText(widget.deadline.difference(widget.now()));
    // The box of a digit grows with the text, or the digits run into each
    // other.
    final digit =
        MediaQuery.textScalerOf(context).scale(widget.style.fontSize ?? 14) *
        _digitWidth;
    return Semantics(
      label: text,
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final char in text.split(''))
              if (char == ':')
                Text(char, style: widget.style)
              else
                SizedBox(
                  width: digit,
                  child: Text(
                    char,
                    textAlign: TextAlign.center,
                    style: widget.style,
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

/// « Fin dans » over the countdown, in the blue panels.
class TimeLeft extends StatelessWidget {
  const TimeLeft({
    required this.deadline,
    required this.style,
    required this.captionStyle,
    super.key,
  });

  final DateTime deadline;
  final TextStyle style;
  final TextStyle captionStyle;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text('Fin dans', style: captionStyle),
        Countdown(deadline: deadline, style: style),
      ],
    );
  }
}
