import 'package:flutter/material.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/ui/core/candidate_looks.dart';
import 'package:votidien/ui/core/duel_parts.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/race_timeline.dart';
import 'package:votidien/ui/core/theme.dart';

/// The space between the two rectangles.
const _gap = 2.0;

/// One evening of the second round: the two finalists, the winner first, with
/// their shares of the expressed votes in tenths of a percent.
class DuelFrame {
  const DuelFrame({
    required this.day,
    required this.places,
    this.voters = 0,
    this.blankVotes = 0,
  });

  final String day;
  final List<(String, int)> places;

  /// Everyone who voted in the second round, blank votes included.
  final int voters;
  final int blankVotes;
}

/// Where a finalist stands on one evening: its stretch of the bar, from 0 to
/// 1, and whether it won.
class _Spot {
  const _Spot({
    required this.start,
    required this.end,
    required this.won,
    required this.share,
  });

  final double start;
  final double end;
  final double won;
  final double share;

  _Spot toward(_Spot other, double t) {
    double mix(double a, double b) => a + (b - a) * t;
    return _Spot(
      start: mix(start, other.start),
      end: mix(end, other.end),
      won: mix(won, other.won),
      share: mix(share, other.share),
    );
  }
}

/// The second round day after day, on the timeline shared with the race: two
/// rectangles as wide as the shares, each finalist inside theirs, in their
/// look, the winner on the left with the badge. The rectangles widen and
/// narrow from one evening to the next, a new winner slides to the left, and
/// new finalists take the place of the old ones in a fade.
class DuelRace extends StatelessWidget {
  const DuelRace({required this.frames, required this.candidates, super.key});

  /// Oldest first.
  final List<DuelFrame> frames;
  final Map<String, Candidate> candidates;

  @override
  Widget build(BuildContext context) {
    if (frames.isEmpty) return const SizedBox.shrink();
    final spots = [for (final frame in frames) _spotsOf(frame)];
    final looks = looksOf(candidates.keys);
    return RaceTimeline(
      days: [
        for (final frame in frames)
          TimelineDay(day: frame.day, voters: frame.voters),
      ],
      builder: (context, at) {
        final frame = frames[at.nearest];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              label: _summary(frame),
              child: ExcludeSemantics(
                child: _draw(spots[at.from], spots[at.to], at, looks),
              ),
            ),
            if (frame.blankVotes > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  blankText(frame.blankVotes, frame.voters),
                  style: bodyStyle(15, color: baroMuted),
                ),
              ),
          ],
        );
      },
    );
  }

  /// A candidate missing from the list is left out, like everywhere else.
  Map<String, _Spot> _spotsOf(DuelFrame frame) {
    final places = [
      for (final place in frame.places.take(2))
        if (candidates.containsKey(place.$1)) place,
    ];
    final total = places.fold<int>(0, (sum, place) => sum + place.$2);
    final spots = <String, _Spot>{};
    var start = 0.0;
    for (final (index, (id, share)) in places.indexed) {
      final width = total == 0 ? 1 / places.length : share / total;
      spots[id] = _Spot(
        start: start,
        end: start + width,
        won: index == 0 ? 1 : 0,
        share: share.toDouble(),
      );
      start += width;
    }
    return spots;
  }

  Widget _draw(
    Map<String, _Spot> from,
    Map<String, _Spot> to,
    TimelineAt at,
    Map<String, CandidateLook> looks,
  ) {
    final eased = Curves.easeInOut.transform(at.progress);
    final ids = {...from.keys, ...to.keys};
    // The finalists who leave come first, so the new ones are drawn on top.
    final ordered = [
      ...ids.where((id) => !to.containsKey(id)),
      ...ids.where(to.containsKey),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = duelBlockHeight(context);
        return SizedBox(
          height: height,
          child: Stack(
            children: [
              for (final id in ordered)
                if (candidates[id] case final candidate?)
                  ..._pieces(
                    candidate,
                    looks[id] ?? lookAt(0),
                    from[id],
                    to[id],
                    at.progress,
                    eased,
                    Size(width, height),
                  ),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _pieces(
    Candidate candidate,
    CandidateLook look,
    _Spot? from,
    _Spot? to,
    double progress,
    double eased,
    Size size,
  ) {
    final width = size.width;
    final (spot, presence) = switch ((from, to)) {
      (final a?, final b?) => (a.toward(b, eased), 1.0),
      (final a?, null) => (a, 1 - progress),
      (null, final b?) => (b, progress),
      (null, null) => (null, 0.0),
    };
    // Gone or not yet there: nothing to draw, nor to hit.
    if (spot == null || presence <= 0) return const [];
    final left = spot.start * width + (spot.start > 0 ? _gap / 2 : 0);
    final right = spot.end * width - (spot.end < 1 ? _gap / 2 : 0);
    return [
      Positioned(
        top: 0,
        left: left,
        width: (right - left).clamp(0.0, width),
        height: size.height,
        child: Opacity(
          opacity: presence,
          child: DuelBlock(
            candidate: candidate,
            look: look,
            share: spot.share.round(),
            won: spot.won,
          ),
        ),
      ),
    ];
  }

  String _summary(DuelFrame frame) {
    final read = [
      for (final (index, (id, share)) in frame.places.take(2).indexed)
        if (candidates[id] case final candidate?)
          [
            candidate.name,
            if (index == 0) candidate.elected.toLowerCase(),
            percentText(share),
          ].join(', '),
    ];
    return '2nd tour du ${longDayText(frame.day)} : ${read.join(' ; ')}';
  }
}
