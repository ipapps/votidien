import 'package:equatable/equatable.dart';
import 'package:votidien/domain/models/today.dart';

class Place extends Equatable {
  const Place({
    required this.candidateId,
    required this.votes,
    required this.shareTenths,
  });

  final String candidateId;
  final int votes;

  /// The share in tenths of a percent: 523 means 52,3 %.
  final int shareTenths;

  @override
  List<Object> get props => [candidateId, votes, shareTenths];
}

class RoundResult extends Equatable {
  const RoundResult({
    required this.round,
    required this.voters,
    required this.ranking,
    this.blankVotes = 0,
  });

  final int round;

  /// Every voter, the blank ones included.
  final int voters;

  /// The shares count the votes for a candidate only, like expressed votes.
  final List<Place> ranking;
  final int blankVotes;

  @override
  List<Object> get props => [round, voters, ranking, blankVotes];
}

class DayResult extends Equatable {
  const DayResult({
    required this.day,
    required this.winnerId,
    required this.rounds,
  });

  final String day;

  /// The first of the second round, once it is closed.
  final String? winnerId;
  final List<RoundResult> rounds;

  RoundResult? roundNumber(int number) {
    return rounds.where((result) => result.round == number).firstOrNull;
  }

  /// Whether this day already holds the results of [closure]. The history can
  /// be a few seconds older than the file that announces the closure.
  bool holds(Closure closure) {
    return day == closure.day && roundNumber(closure.round) != null;
  }

  @override
  List<Object?> get props => [day, winnerId, rounds];
}

/// The end of one closed round, as `days/{jour}.json` gives it.
class RoundVotes extends Equatable {
  const RoundVotes({required this.round, required this.votes, this.blank = 0});

  final int round;

  /// The votes of each candidate, by candidate id.
  final Map<String, int> votes;

  /// The blank votes, which go to no candidate.
  final int blank;

  @override
  List<Object> get props => [round, votes, blank];
}

/// The closed rounds of a day. `rankDay` rebuilds the results from them.
class DayVotes extends Equatable {
  const DayVotes({required this.day, required this.rounds});

  final String day;
  final List<RoundVotes> rounds;

  @override
  List<Object> get props => [day, rounds];
}
