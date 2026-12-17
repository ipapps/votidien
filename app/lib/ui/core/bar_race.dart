import 'dart:math';

import 'package:flutter/material.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/use_cases/rank_day.dart';
import 'package:votidien/ui/core/candidate_looks.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/race_row.dart';
import 'package:votidien/ui/core/race_timeline.dart';
import 'package:votidien/ui/core/race_zone.dart';
import 'package:votidien/ui/core/text_scaling.dart';

/// The overtakes happen in the first half of each evening, then the bars hold
/// their places: two names overlap only for a moment.
const _overtake = Interval(0, 0.5, curve: Curves.easeInOut);

/// One evening of the race: the first-round shares of every voter, in tenths
/// of a percent.
class RaceFrame {
  const RaceFrame({
    required this.day,
    required this.shares,
    this.blank = 0,
    this.voters = 0,
    this.votes = const {},
    this.blankVotes = 0,
  });

  final String day;

  /// By candidate id.
  final Map<String, int> shares;

  /// The blank vote, which runs at its place like a candidate.
  final int blank;

  /// Everyone who voted in the first round that evening.
  final int voters;

  /// The votes of each candidate, by id: they set the order, as on the
  /// server. Without them, the shares do.
  final Map<String, int> votes;
  final int blankVotes;

  /// What ranks a candidate, or the blank vote, on this evening.
  int countOf(String id, {required bool blankVote}) {
    if (votes.isEmpty) return blankVote ? blank : shares[id] ?? 0;
    return blankVote ? blankVotes : votes[id] ?? 0;
  }
}

/// The blank vote among the ids of the race: no candidate id has a space.
const _blankId = ' blank';

/// The first round day after day, every candidate on its bar, on the
/// timeline shared with the duel: the bars grow and overtake each other.
class BarRace extends StatelessWidget {
  const BarRace({required this.frames, required this.candidates, super.key});

  /// Oldest first.
  final List<RaceFrame> frames;
  final Map<String, Candidate> candidates;

  @override
  Widget build(BuildContext context) {
    final race = _Race(frames, candidates);
    if (frames.isEmpty || race.ids.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final sizes = race.sizesFor(context, constraints.maxWidth);
        return RaceTimeline(
          days: [
            for (final frame in frames)
              TimelineDay(day: frame.day, voters: frame.voters),
          ],
          builder: (context, at) => Semantics(
            label: race.summary(at.nearest),
            child: ExcludeSemantics(child: race.draw(at, sizes)),
          ),
        );
      },
    );
  }
}

/// The places of every evening, worked out once for the whole replay.
class _Race {
  _Race(this.frames, this.candidates) {
    final known = {
      for (final frame in frames)
        ...frame.shares.keys.where(candidates.containsKey),
    };
    candidateCount = known.length;
    ids = [
      ...known,
      if (known.isNotEmpty && frames.any((frame) => frame.blank > 0)) _blankId,
    ];
    ranks = [for (final frame in frames) _rank(frame)];
    zones = [for (final places in ranks) _zoneRows(places)];
    looks = looksOf(candidates.keys);
  }

  final List<RaceFrame> frames;
  final Map<String, Candidate> candidates;
  late final int candidateCount;

  /// A candidate missing from the list is left out, like everywhere else.
  /// Without any candidate, the blank vote stays out too.
  late final List<String> ids;
  late final List<Map<String, int>> ranks;
  late final List<double> zones;
  late final Map<String, CandidateLook> looks;

  /// The order of the server: the most votes, then the oldest, then the
  /// name. The blank vote takes its place by its votes, and never wins a tie.
  Map<String, int> _rank(RaceFrame frame) {
    int count(String id) => frame.countOf(id, blankVote: id == _blankId);
    final sorted = [...ids]
      ..sort((a, b) {
        if (a == _blankId || b == _blankId) {
          final byCount = count(b).compareTo(count(a));
          return byCount != 0 ? byCount : (a == _blankId ? 1 : -1);
        }
        return compareContenders(a, count(a), b, count(b), candidates);
      });
    return {for (final (place, id) in sorted.indexed) id: place};
  }

  int value(RaceFrame frame, String id) {
    return id == _blankId ? frame.blank : frame.shares[id] ?? 0;
  }

  /// The zone holds the first two candidates, and the blank vote with them
  /// when it is ahead of one of them.
  double _zoneRows(Map<String, int> places) {
    final blank = places[_blankId];
    return raceQualified + (blank != null && blank < raceQualified ? 1 : 0);
  }

  String name(String id) {
    return id == _blankId ? 'Vote blanc' : candidates[id]?.name ?? id;
  }

  /// The sizes of the race at the text size of the phone. When a name would
  /// be cut on the line of its bar, every name goes over its bar, so that the
  /// lines keep one height all along. The usual text judges each evening at
  /// rest, so that a name cut only on the way between two evenings leaves
  /// the lines as they are; a larger one, every length the replay goes
  /// through.
  RaceSizes sizesFor(BuildContext context, double width) {
    final sizes = RaceSizes.of(context, width: width);
    final usual = MediaQuery.textScalerOf(context).scale(1) <= 1;
    List<({double fill, double share})> evenings(String id) => [
      for (final frame in frames)
        if (ids.map((other) => value(frame, other)).fold(0, max)
            case final highest when highest > 0)
          (
            fill: value(frame, id) / highest,
            share: textSize(
              context,
              percentText(value(frame, id)),
              raceValueStyle(),
            ).width,
          ),
    ];
    bool fits(String id, List<({double fill, double share})> judged) {
      final fills = [for (final evening in judged) evening.fill];
      return nameFitsLine(
        nameWidth: textSize(context, name(id), raceNameStyle()).width,
        shareWidth: judged.map((evening) => evening.share).reduce(max),
        width: width,
        shortest: fills.reduce(min),
        longest: fills.reduce(max),
        sizes: sizes,
      );
    }

    final cut = ids.any((id) {
      final all = evenings(id);
      if (all.isEmpty) return false;
      final judged = usual
          ? [
              for (final evening in all) [evening],
            ]
          : [all];
      return judged.any((part) => !fits(id, part));
    });
    return cut ? sizes.withNamesAbove() : sizes;
  }

  Widget draw(TimelineAt at, RaceSizes sizes) {
    final eased = _overtake.transform(at.progress);
    double share(String id) => _lerp(
      value(frames[at.from], id).toDouble(),
      value(frames[at.to], id).toDouble(),
      at.progress,
    );
    double place(String id) => _lerp(
      (ranks[at.from][id] ?? ids.length).toDouble(),
      (ranks[at.to][id] ?? ids.length).toDouble(),
      eased,
    );
    final highest = ids.map(share).fold<double>(0, max);
    final zone = candidateCount > raceQualified;
    final zoneRows = zone ? _lerp(zones[at.from], zones[at.to], eased) : null;
    return SizedBox(
      height: raceHeight(ids.length, zone: zone, sizes: sizes),
      child: Stack(
        children: [
          if (zoneRows != null)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: sizes.caption + sizes.row * zoneRows + raceZoneGap,
              child: QualificationZone(rows: zoneRows, sizes: sizes),
            ),
          for (final id in ids)
            Positioned(
              top: raceTop(place(id), zoneRows: zoneRows, sizes: sizes),
              left: 0,
              right: 0,
              height: sizes.row,
              child: RaceRow(
                name: name(id),
                candidate: candidates[id],
                look: id == _blankId ? blankLook : looks[id] ?? lookAt(0),
                share: share(id),
                fill: highest == 0 ? 0 : share(id) / highest,
                sizes: sizes,
              ),
            ),
        ],
      ),
    );
  }

  String summary(int index) {
    final frame = frames[index];
    final places = ranks[index];
    final order = [...ids]
      ..sort((a, b) => (places[a] ?? 0).compareTo(places[b] ?? 0));
    final read = [
      for (final id in order) '${name(id)}, ${percentText(value(frame, id))}',
    ];
    final qualified = [
      for (final id in order.where((id) => id != _blankId).take(raceQualified))
        name(id),
    ];
    return '1er tour du ${longDayText(frame.day)} : ${read.join(' ; ')}. '
        'Qualifiés pour le 2nd tour : ${qualified.join(' et ')}';
  }
}

double _lerp(double from, double to, double progress) {
  return from + (to - from) * progress;
}
