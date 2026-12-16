import 'package:equatable/equatable.dart';
import 'package:votidien/domain/models/today.dart';

/// The server counts the voters every 30 seconds, and the files stay a few
/// seconds in the cache. A vote just made from here shows at once: the count
/// is at least the one shown when the ballot opened, plus this vote. It never
/// counts twice, even if the server caught up behind the ballot. A vote found
/// at the opening was already counted, and so was the renewal of someone who
/// then votes.
class OwnVote extends Equatable {
  const OwnVote({this.atBallot, this.counted});

  /// The day, the round and the count on screen when the ballot opened.
  final (String, int, int)? atBallot;

  /// The day and round of the vote made, and the count that must show at
  /// least.
  final (String, int, int)? counted;

  /// The person leaves for the ballot on [day], with [shown] on screen.
  OwnVote openBallot(String day, Live? shown) {
    return OwnVote(
      atBallot: switch (shown) {
        Live(:final round?, :final voters) => (day, round, voters),
        _ => null,
      },
      counted: counted,
    );
  }

  /// Takes in the vote, when [live] of [day] comes after the ballot just
  /// left and the voter has voted there.
  OwnVote take(
    Live? live,
    String day, {
    required bool countedBefore,
    required bool votedNow,
  }) {
    final round = live?.round;
    if (round == null) return this;
    return switch (atBallot) {
      (final openedOn, final openedIn, final shown)
          when votedNow &&
              !countedBefore &&
              openedOn == day &&
              openedIn == round =>
        OwnVote(atBallot: atBallot, counted: (day, round, shown + 1)),
      _ => this,
    };
  }

  /// [live] of [day], with the vote made in it.
  Live? onto(Live? live, String day) {
    final round = live?.round;
    if (live == null || round == null) return live;
    return switch (counted) {
      (final votedOn, final votedIn, final floor)
          when votedOn == day && votedIn == round && floor > live.voters =>
        Live(round: round, voters: floor),
      _ => live,
    };
  }

  @override
  List<Object?> get props => [atBallot, counted];
}
