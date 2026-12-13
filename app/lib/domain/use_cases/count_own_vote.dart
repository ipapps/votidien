import 'package:votidien/domain/models/today.dart';

/// The server counts the voters every 30 seconds, and the files stay a few
/// seconds in the cache. A vote just made from here shows at once: the count
/// is at least the one shown when the ballot opened, plus this vote. It never
/// counts twice, even if the server caught up behind the ballot. A vote found
/// at the opening was already counted, and so was the renewal of someone who
/// then votes.
class CountOwnVote {
  /// The day, the round and the count on screen when the ballot opened.
  (String, int, int)? _atBallot;

  /// The day and round of that vote, and the count that must show at least.
  (String, int, int)? _ownVote;

  /// The person leaves for the ballot on [day], with [shown] on screen.
  void openBallot(String day, Live? shown) {
    _atBallot = switch (shown) {
      Live(:final round?, :final voters) => (day, round, voters),
      _ => null,
    };
  }

  Live? call(
    Live? live,
    String day, {
    required bool countedBefore,
    required bool votedNow,
  }) {
    final round = live?.round;
    if (live == null || round == null) return live;
    if (_atBallot case (final openedOn, final openedIn, final shown)
        when votedNow &&
            !countedBefore &&
            openedOn == day &&
            openedIn == round) {
      _ownVote = (day, round, shown + 1);
    }
    return switch (_ownVote) {
      (final votedOn, final votedIn, final floor)
          when votedOn == day && votedIn == round && floor > live.voters =>
        Live(round: round, voters: floor),
      _ => live,
    };
  }
}
