import 'dart:math';

import 'package:flutter/material.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/theme.dart';

/// Each evening of a short replay takes this long.
const _dayDuration = Duration(milliseconds: 900);

/// No replay lasts longer, however many evenings since the launch: from
/// eighteen evenings on, they share these fifteen seconds.
const _longestReplay = Duration(seconds: 15);

/// How long a replay of [evenings] lasts, from the first to the last.
Duration replayDuration(int evenings) {
  final paced = _dayDuration * max(evenings - 1, 1);
  return Duration(
    microseconds: min(paced.inMicroseconds, _longestReplay.inMicroseconds),
  );
}

/// One evening of a replay, as its top line shows it.
class TimelineDay {
  const TimelineDay({required this.day, this.voters = 0});

  final String day;

  /// Everyone who voted in that round that evening, blank votes included.
  final int voters;
}

/// Where a replay stands: between the evenings [from] and [to], [progress] of
/// the way. On an evening, [progress] is zero.
class TimelineAt {
  const TimelineAt({
    required this.from,
    required this.to,
    required this.progress,
  });

  factory TimelineAt.of(double position, int days) {
    final from = min(position.floor(), max(days - 2, 0));
    return TimelineAt(
      from: from,
      to: min(from + 1, days - 1),
      progress: (position - from).clamp(0.0, 1.0),
    );
  }

  final int from;
  final int to;
  final double progress;

  /// The evening the replay is closest to, the one its top line names.
  int get nearest => progress < 0.5 ? from : to;
}

/// The evenings one after the other: the date and the voters of the evening
/// on top, a play button and a progress bar under them, then [builder] draws
/// the evening where the replay stands. It opens on the last evening. Its
/// position is purely visual state, so it stays here.
class RaceTimeline extends StatefulWidget {
  const RaceTimeline({required this.days, required this.builder, super.key});

  /// Oldest first.
  final List<TimelineDay> days;
  final Widget Function(BuildContext context, TimelineAt at) builder;

  @override
  State<RaceTimeline> createState() => _RaceTimelineState();
}

class _RaceTimelineState extends State<RaceTimeline>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    value: 1,
    duration: replayDuration(widget.days.length),
  )..addStatusListener((_) => setState(() {}));

  @override
  void didUpdateWidget(RaceTimeline old) {
    super.didUpdateWidget(old);
    if (old.days.length != widget.days.length ||
        old.days.lastOrNull?.day != widget.days.lastOrNull?.day) {
      _controller
        ..duration = replayDuration(widget.days.length)
        ..value = 1;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  int get _days => widget.days.length;

  /// Plays from where it stands, pauses, or starts again once at the end.
  void _toggle() {
    if (_controller.isAnimating) {
      setState(_controller.stop);
    } else if (_controller.value >= 1) {
      _controller.forward(from: 0);
    } else {
      _controller.forward();
    }
  }

  void _seek(double value) {
    _controller
      ..stop()
      ..value = value;
  }

  /// A released progress bar lands on the nearest evening.
  void _settle(double value) {
    _controller.value = (value * (_days - 1)).round() / (_days - 1);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.days.isEmpty) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final at = TimelineAt.of(_controller.value * (_days - 1), _days);
        final from = widget.days[at.from];
        final to = widget.days[at.to];
        final voters = (from.voters + (to.voters - from.voters) * at.progress)
            .round();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    longDayText(widget.days[at.nearest].day),
                    style: displayStyle(28, color: baroBlue),
                  ),
                ),
                if (voters > 0) VotersCount(voters: voters),
              ],
            ),
            // Under the date, so both stay in sight while the evenings run.
            if (_days > 1) _controls(),
            const SizedBox(height: 12),
            widget.builder(context, at),
          ],
        );
      },
    );
  }

  Widget _controls() {
    final playing = _controller.isAnimating;
    final (icon, label) = switch ((playing, _controller.value >= 1)) {
      (true, _) => (Icons.pause, 'Pause'),
      (false, true) => (Icons.replay, 'Relancer'),
      (false, false) => (Icons.play_arrow, 'Lecture'),
    };
    return Row(
      children: [
        IconButton(
          tooltip: label,
          color: baroBlue,
          onPressed: _toggle,
          icon: Icon(icon, size: 28),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: baroBlue,
              inactiveTrackColor: baroLine,
              thumbColor: baroBlue,
              overlayColor: baroBlue.withValues(alpha: 0.12),
              trackHeight: 4,
            ),
            child: Slider(
              value: _controller.value,
              semanticFormatterCallback: (value) => longDayText(
                widget.days[(value * (_days - 1)).round()].day,
              ),
              onChanged: _seek,
              onChangeEnd: _settle,
            ),
          ),
        ),
      ],
    );
  }
}

/// « 1 504 » or « 12k » beside a small figure: how many voted that evening.
class VotersCount extends StatelessWidget {
  const VotersCount({required this.voters, super.key});

  final int voters;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${thousandsText(voters)} ${voters > 1 ? 'votants' : 'votant'}',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            const Icon(Icons.person, size: 22, color: baroBlue),
            Text(
              shortCountText(voters),
              style: displayStyle(22, color: baroBlue),
            ),
          ],
        ),
      ),
    );
  }
}
