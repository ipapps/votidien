import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/domain/use_cases/rank_day.dart';

/// A closed day built from its raw votes, ranked in the order of the server,
/// as `history.json` gives it. The winner is the first of the duel.
DayResult rankedDay(
  String date,
  Map<String, Candidate> candidates, {
  Map<String, int>? first,
  Map<String, int>? second,
  int firstBlank = 0,
}) {
  RoundResult ranked(int number, Map<String, int> votes, int blank) {
    final expressed = votes.values.fold(0, (sum, count) => sum + count);
    final entries = votes.entries.toList()
      ..sort(
        (a, b) => compareContenders(a.key, a.value, b.key, b.value, candidates),
      );
    return RoundResult(
      round: number,
      voters: expressed + blank,
      blankVotes: blank,
      ranking: [
        for (final MapEntry(key: id, value: count) in entries)
          Place(
            candidateId: id,
            votes: count,
            shareTenths: shareTenthsOf(count, expressed),
          ),
      ],
    );
  }

  final duel = second == null ? null : ranked(2, second, 0);
  return DayResult(
    day: date,
    winnerId: duel?.ranking.firstOrNull?.candidateId,
    rounds: [?(first == null ? null : ranked(1, first, firstBlank)), ?duel],
  );
}
