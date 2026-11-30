import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/results.dart';

/// Rebuilds a day from its raw votes, with the rules of the server: the most
/// votes first, then the oldest, then the first name alphabetically. The
/// winner is the first of the second round, once it is closed.
DayResult rankDay(DayVotes day, Map<String, Candidate> candidates) {
  final rounds = [for (final round in day.rounds) _ranked(round, candidates)];
  final second = rounds.where((round) => round.round == 2).firstOrNull;
  return DayResult(
    day: day.day,
    winnerId: second?.ranking.firstOrNull?.candidateId,
    rounds: rounds,
  );
}

/// The shares leave the blank votes out, like expressed votes; the voters
/// count them.
RoundResult _ranked(RoundVotes round, Map<String, Candidate> candidates) {
  final expressed = round.votes.values.fold(0, (sum, votes) => sum + votes);
  final entries = round.votes.entries.toList()
    ..sort(
      (a, b) => compareContenders(a.key, a.value, b.key, b.value, candidates),
    );
  return RoundResult(
    round: round.round,
    voters: expressed + round.blank,
    blankVotes: round.blank,
    ranking: [
      for (final MapEntry(key: candidateId, value: votes) in entries)
        Place(
          candidateId: candidateId,
          votes: votes,
          shareTenths: shareTenthsOf(votes, expressed),
        ),
    ],
  );
}

/// The order of the server, which picks the duel: the most votes first, then
/// the oldest, then the first name alphabetically. Every ranking of the app
/// follows it, so that the first two shown are always the real finalists.
int compareContenders(
  String a,
  int aVotes,
  String b,
  int bVotes,
  Map<String, Candidate> candidates,
) {
  final byVotes = bVotes.compareTo(aVotes);
  if (byVotes != 0) return byVotes;
  final (first, second) = (candidates[a], candidates[b]);
  if (first == null || second == null) return a.compareTo(b);
  final byAge = first.birthDate.compareTo(second.birthDate);
  return byAge != 0 ? byAge : first.name.compareTo(second.name);
}

/// Tenths of a percent, rounded like the server: 314 means 31,4 %.
int shareTenthsOf(int votes, int voters) {
  return voters == 0 ? 0 : (votes * 1000 + voters ~/ 2) ~/ voters;
}
