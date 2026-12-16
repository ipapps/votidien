import 'dart:async';

import 'package:flutter/material.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/pills.dart';
import 'package:votidien/ui/core/theme.dart';

/// Where a round of the day stands.
enum RoundStep { done, live, coming }

/// One round on the strip of the day, between two times of the published
/// hours.
class DaySegment {
  const DaySegment({
    required this.round,
    required this.opens,
    required this.closes,
    required this.step,
  });

  final int round;

  /// « 08:00 », as the server publishes it.
  final String opens;
  final String closes;
  final RoundStep step;
}

/// How far a round has gone, from 0 to 1. The live one is measured back from
/// its [deadline], in the clock of this phone, so the server stays the only
/// judge of the time.
double progressOf(DaySegment segment, DateTime? deadline, DateTime now) {
  switch (segment.step) {
    case RoundStep.done:
      return 1;
    case RoundStep.coming:
      return 0;
    case RoundStep.live:
      final length = _minutes(segment.closes) - _minutes(segment.opens);
      if (deadline == null || length <= 0) return 0;
      final left = deadline.difference(now).inSeconds / 60;
      return (1 - left / length).clamp(0, 1).toDouble();
  }
}

int _minutes(String time) {
  return switch (time.split(':')) {
    [final hours, final minutes] =>
      (int.tryParse(hours) ?? 0) * 60 + (int.tryParse(minutes) ?? 0),
    _ => 0,
  };
}

/// The rounds of the day side by side, the hours below, and where the day
/// stands now. The first round takes three fifths of the width and the second
/// two, so the short second round stays readable: the strip is not to scale.
/// The moment shown moves on its own, which is purely visual state, so it
/// stays in this widget and out of the Blocs.
class DayStrip extends StatefulWidget {
  const DayStrip({
    required this.segments,
    required this.deadline,
    this.now = DateTime.now,
    super.key,
  });

  final List<DaySegment> segments;

  /// When the live round closes, in the clock of this phone.
  final DateTime? deadline;
  final DateTime Function() now;

  @override
  State<DayStrip> createState() => _DayStripState();
}

class _DayStripState extends State<DayStrip> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  String get _summary {
    String state(RoundStep step) => switch (step) {
      RoundStep.done => 'terminé',
      RoundStep.live => 'en cours',
      RoundStep.coming => 'à venir',
    };
    return [
      for (final segment in widget.segments) _part(segment, state),
    ].join('. ');
  }

  String _part(DaySegment segment, String Function(RoundStep) state) {
    final from = hourText(segment.opens);
    final to = hourText(segment.closes);
    return '${roundText(segment.round)} de $from à $to, ${state(segment.step)}';
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.now();
    final segments = widget.segments;
    return Semantics(
      label: _summary,
      child: ExcludeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            for (final (index, segment) in segments.indexed)
              Expanded(
                // Beside the duel, the first round takes more room.
                flex: segment.round == 1 ? 3 : 2,
                child: _Segment(
                  segment: segment,
                  progress: progressOf(segment, widget.deadline, now),
                  last: index == segments.length - 1,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.segment,
    required this.progress,
    required this.last,
  });

  final DaySegment segment;
  final double progress;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final faded = baroWhite.withValues(alpha: 0.7);
    final label = segment.step == RoundStep.coming ? faded : baroWhite;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          roundText(segment.round),
          style: bodyStyle(13, weight: FontWeight.w700, color: label),
        ),
        const SizedBox(height: 4),
        _Track(step: segment.step, progress: progress),
        const SizedBox(height: 4),
        Row(
          children: [
            Text(hourText(segment.opens), style: bodyStyle(13, color: faded)),
            const Spacer(),
            if (last)
              Text(
                hourText(segment.closes),
                style: bodyStyle(13, color: faded),
              ),
          ],
        ),
      ],
    );
  }
}

class _Track extends StatelessWidget {
  const _Track({required this.step, required this.progress});

  static const _height = 16.0;

  final RoundStep step;
  final double progress;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _height,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          SizedBox(
            height: 6,
            width: double.infinity,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: baroWhite.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          FractionallySizedBox(
            widthFactor: progress,
            child: SizedBox(
              height: 6,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: step == RoundStep.live ? baroRed : baroWhite,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ),
          if (step == RoundStep.live)
            Align(
              alignment: Alignment(progress * 2 - 1, 0),
              child: const _Now(),
            ),
        ],
      ),
    );
  }
}

/// The moment of the day: the red dot of a live round, ringed in white.
class _Now extends StatelessWidget {
  const _Now();

  @override
  Widget build(BuildContext context) {
    return const SizedBox.square(
      dimension: _Track._height,
      child: DecoratedBox(
        decoration: BoxDecoration(color: baroWhite, shape: BoxShape.circle),
        child: Center(child: LiveDot()),
      ),
    );
  }
}
