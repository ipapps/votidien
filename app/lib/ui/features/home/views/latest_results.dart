import 'package:flutter/material.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/domain/models/today.dart';
import 'package:votidien/domain/use_cases/rank_day.dart';
import 'package:votidien/ui/core/bar_race.dart';
import 'package:votidien/ui/core/duel_race.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/round_tabs.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/features/home/views/first_round_share.dart';

List<DayResult> _upTo(List<DayResult> history, DayResult day) {
  return [
    ...history.where((result) => result.day.compareTo(day.day) < 0),
    day,
  ];
}

/// The evenings of the replay: the first round of every closed day since the
/// launch, up to [day], oldest first. The day itself comes last
/// even when the history does not hold it yet. The shares are of every voter,
/// so that the blank vote runs at its place, like a candidate.
List<RaceFrame> raceFrames(List<DayResult> history, DayResult day) {
  return [
    for (final result in _upTo(history, day))
      if (result.roundNumber(1) case final first?)
        RaceFrame(
          day: result.day,
          shares: {
            for (final place in first.ranking)
              place.candidateId: shareTenthsOf(place.votes, first.voters),
          },
          blank: shareTenthsOf(first.blankVotes, first.voters),
          voters: first.voters,
          votes: {
            for (final place in first.ranking) place.candidateId: place.votes,
          },
          blankVotes: first.blankVotes,
        ),
  ];
}

/// The evenings of the duel: the second round of every closed day since the
/// launch, up to [day], the winner first, with the shares of the expressed
/// votes, as the real election counts them.
List<DuelFrame> duelFrames(List<DayResult> history, DayResult day) {
  return [
    for (final result in _upTo(history, day))
      if (result.roundNumber(2) case final second?)
        DuelFrame(
          day: result.day,
          places: [
            for (final place in second.ranking)
              if (place.candidateId == result.winnerId)
                (place.candidateId, place.shareTenths),
            for (final place in second.ranking)
              if (place.candidateId != result.winnerId)
                (place.candidateId, place.shareTenths),
          ],
          voters: second.voters,
          blankVotes: second.blankVotes,
        ),
  ];
}

DateTime _utcDay(String day) {
  final date = DateTime.parse(day);
  return DateTime.utc(date.year, date.month, date.day);
}

/// Which evening the results are, seen from today: « Hier soir »,
/// « Résultats du 1er tour » while only today's first round is closed,
/// « Ce soir » once the duel is out. An older evening of the week goes by its
/// day, « Jeudi soir », and an older one by its date.
String eveningTitle(Today today, DayResult day) {
  final gap = _utcDay(today.day).difference(_utcDay(day.day)).inDays;
  if (gap <= 0) {
    final duelOut = day.roundNumber(2) != null;
    return duelOut ? 'Ce soir' : 'Résultats du 1er tour';
  }
  if (gap == 1) return 'Hier soir';
  if (gap < 7) {
    final weekday = weekdayText(day.day);
    return '${weekday[0].toUpperCase()}${weekday.substring(1)} soir';
  }
  return 'Le ${dateText(_utcDay(day.day))}';
}

/// The round shown first: the duel once tonight's is out, the news of the
/// evening, and the first round otherwise.
int firstShownRound(Today today, DayResult day) {
  return day.day == today.day && day.roundNumber(2) != null ? 2 : 1;
}

/// Which evening the results are, above their tabs.
class EveningTitle extends StatelessWidget {
  const EveningTitle({required this.today, required this.day, super.key});

  final Today today;
  final DayResult day;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(
        eveningTitle(today, day),
        style: displayStyle(36, color: baroBlue),
      ),
    );
  }
}

/// The last published results, under the blue panel.
class LatestResults extends StatelessWidget {
  const LatestResults({
    required this.today,
    required this.day,
    required this.history,
    required this.candidates,
    super.key,
  });

  final Today today;
  final DayResult day;
  final List<DayResult> history;
  final Map<String, Candidate> candidates;

  @override
  Widget build(BuildContext context) {
    final frames = raceFrames(history, day);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EveningTitle(today: today, day: day),
        const SizedBox(height: 12),
        RoundTabs(
          initialRound: firstShownRound(today, day),
          firstTrailing: frames.isEmpty
              ? null
              : FirstRoundShareButton(
                  frame: frames.last,
                  candidates: candidates,
                ),
          first: frames.isEmpty
              ? PendingResults(
                  'Résultats du 1er tour à '
                  '${hourText(today.hours.firstCloses)}.',
                )
              : BarRace(frames: frames, candidates: candidates),
          second: SecondRound(
            today: today,
            day: day,
            history: history,
            candidates: candidates,
          ),
        ),
      ],
    );
  }
}

/// The duel of the evening on its timeline, or when it comes out.
class SecondRound extends StatelessWidget {
  const SecondRound({
    required this.today,
    required this.day,
    required this.history,
    required this.candidates,
    super.key,
  });

  final Today today;
  final DayResult day;
  final List<DayResult> history;
  final Map<String, Candidate> candidates;

  @override
  Widget build(BuildContext context) {
    if (day.roundNumber(2) == null) {
      return PendingResults(
        'Résultats du duel à ${hourText(today.hours.secondCloses)}.',
      );
    }
    return DuelRace(frames: duelFrames(history, day), candidates: candidates);
  }
}

/// When results still to come are out.
class PendingResults extends StatelessWidget {
  const PendingResults(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(message, style: bodyStyle(17, color: baroMuted)),
    );
  }
}
