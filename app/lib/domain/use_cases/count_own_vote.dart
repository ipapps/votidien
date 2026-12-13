import 'package:votidien/domain/models/today.dart';

/// The server counts the voters every 30 seconds, and the files stay a few
/// seconds in the cache. A vote just made from here shows at once: the count
/// goes up by one until the server's count catches up, never twice. A vote
/// found at the opening was already counted, and so was the renewal of someone
/// who then votes.
class CountOwnVote {
  /// The day and round of that vote, and the count that must show at least.
  (String, int, int)? _ownVote;

  /// [shownBefore] is the count on screen before this refresh, if any.
  Live? call(
    Live? live,
    String day, {
    required bool countedBefore,
    required bool votedNow,
    required int? shownBefore,
  }) {
    final round = live?.round;
    if (live == null || round == null) return live;
    if (!countedBefore && votedNow && shownBefore != null) {
      _ownVote = (day, round, shownBefore + 1);
    }
    return switch (_ownVote) {
      (final votedOn, final votedIn, final floor)
          when votedOn == day && votedIn == round && floor > live.voters =>
        Live(round: round, voters: floor),
      _ => live,
    };
  }
}
