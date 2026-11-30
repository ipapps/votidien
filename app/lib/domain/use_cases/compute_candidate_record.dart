import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/candidate_record.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/domain/models/shifts.dart';
import 'package:votidien/domain/use_cases/rank_day.dart';

/// How many evenings the curve of a candidate goes back, like the replays of
/// the home screen.
const _evenings = 14;

/// The record of one candidate, from the closed days, oldest first, and the
/// latest shifts. The shares are those of the votes for a candidate, as on the
/// Results page and in the Tendances. At equal numbers, the flows follow the
/// one order of the app, [compareContenders].
CandidateRecord computeCandidateRecord(
  String candidateId,
  List<DayResult> days,
  Shifts shifts,
  Map<String, Candidate> candidates,
) {
  final firsts = [
    for (final day in days)
      if (day.roundNumber(1) case final round?) (day: day.day, round: round),
  ];
  final recent = firsts.length > _evenings
      ? firsts.sublist(firsts.length - _evenings)
      : firsts;
  final duels = [for (final day in days) ?day.roundNumber(2)];
  final flows = [
    for (final flow in shifts.daily)
      if (flow.fromId == candidateId) flow,
  ];
  final latest = firsts.lastOrNull;
  return CandidateRecord(
    latest: latest == null
        ? null
        : _placeIn(latest.day, latest.round, candidateId),
    evenings: [for (final first in recent) first.day],
    shares: [for (final first in recent) _shareIn(first.round, candidateId)],
    duels: duels.where((round) => _holds(round, candidateId)).length,
    duelEvenings: duels.length,
    wins: days.where((day) => day.winnerId == candidateId).length,
    flowsDay: shifts.day,
    stayed: flows.where((flow) => flow.toId == candidateId).firstOrNull,
    departures:
        [
          for (final flow in flows)
            if (flow.toId != candidateId) flow,
        ]..sort(
          (a, b) =>
              compareContenders(a.toId, a.voters, b.toId, b.voters, candidates),
        ),
    arrivals: shifts.daily
        .where((flow) => flow.toId == candidateId && flow.fromId != candidateId)
        .fold(0, (sum, flow) => sum + flow.voters),
    loyalty: shifts.loyalty
        .where((loyalty) => loyalty.candidateId == candidateId)
        .firstOrNull,
  );
}

RoundPlace _placeIn(String day, RoundResult round, String candidateId) {
  final index = round.ranking.indexWhere(
    (place) => place.candidateId == candidateId,
  );
  return RoundPlace(
    day: day,
    shareTenths: _shareIn(round, candidateId),
    rank: index < 0 ? null : index + 1,
    voters: round.voters,
  );
}

int _shareIn(RoundResult round, String candidateId) {
  return round.ranking
          .where((place) => place.candidateId == candidateId)
          .firstOrNull
          ?.shareTenths ??
      0;
}

bool _holds(RoundResult round, String candidateId) {
  return round.ranking.any((place) => place.candidateId == candidateId);
}
