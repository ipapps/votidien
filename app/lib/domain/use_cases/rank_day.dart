import 'package:votidien/domain/models/candidate.dart';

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
