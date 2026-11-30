import 'package:equatable/equatable.dart';
import 'package:votidien/domain/models/shifts.dart';

/// How many times a candidate won an evening, or reached its duel.
class Tally extends Equatable {
  const Tally({required this.candidateId, required this.count});

  final String candidateId;
  final int count;

  @override
  List<Object> get props => [candidateId, count];
}

/// Evenings won in a row. Only the evenings that were held count, so a day of
/// silence never breaks a run.
class Streak extends Equatable {
  const Streak({
    required this.candidateId,
    required this.evenings,
    required this.lastDay,
  });

  final String candidateId;
  final int evenings;

  /// The last evening of the run.
  final String lastDay;

  @override
  List<Object> get props => [candidateId, evenings, lastDay];
}

/// The first-round share of a candidate, a week apart.
class ShareMove extends Equatable {
  const ShareMove({
    required this.candidateId,
    required this.fromTenths,
    required this.toTenths,
  });

  final String candidateId;
  final int fromTenths;
  final int toTenths;

  int get gapTenths => toTenths - fromTenths;

  @override
  List<Object> get props => [candidateId, fromTenths, toTenths];
}

/// Two first rounds a week apart, with their voters, and the largest moves
/// between them. Both moves are always shown, never one without the other.
class WeekMoves extends Equatable {
  const WeekMoves({
    required this.fromDay,
    required this.fromVoters,
    required this.toDay,
    required this.toVoters,
    required this.rise,
    required this.fall,
  });

  final String fromDay;
  final int fromVoters;
  final String toDay;
  final int toVoters;
  final ShareMove? rise;
  final ShareMove? fall;

  @override
  List<Object?> get props => [fromDay, fromVoters, toDay, toVoters, rise, fall];
}

/// The voters of the first rounds: the latest, and the most.
class Turnout extends Equatable {
  const Turnout({
    required this.latestDay,
    required this.latestVoters,
    required this.recordDay,
    required this.recordVoters,
  });

  final String latestDay;
  final int latestVoters;
  final String recordDay;
  final int recordVoters;

  @override
  List<Object> get props => [latestDay, latestVoters, recordDay, recordVoters];
}

/// The voters who chose someone else than at their last vote.
class Turnover extends Equatable {
  const Turnover({
    required this.changed,
    required this.voters,
    required this.shareTenths,
  });

  final int changed;
  final int voters;
  final int shareTenths;

  @override
  List<Object> get props => [changed, voters, shareTenths];
}

/// The voters who came to a candidate and those who left, in the daily flows.
class Balance extends Equatable {
  const Balance({
    required this.candidateId,
    required this.arrived,
    required this.left,
  });

  final String candidateId;
  final int arrived;
  final int left;

  int get net => arrived - left;

  @override
  List<Object> get props => [candidateId, arrived, left];
}

/// Everything the Tendance tab shows. Only global figures: there is never an
/// individual journey here.
class Trends extends Equatable {
  const Trends({
    required this.days,
    required this.evenings,
    required this.wins,
    required this.currentStreak,
    required this.recordStreak,
    required this.duels,
    required this.week,
    required this.turnout,
    required this.turnover,
    required this.gainer,
    required this.loser,
    required this.shifts,
  });

  /// The days with at least one closed round.
  final int days;

  /// The evenings with a winner.
  final int evenings;

  /// The evenings won by each candidate, the most first.
  final List<Tally> wins;
  final Streak? currentStreak;
  final Streak? recordStreak;

  /// The duels reached by each candidate, the most first.
  final List<Tally> duels;
  final WeekMoves? week;
  final Turnout? turnout;
  final Turnover? turnover;
  final Balance? gainer;
  final Balance? loser;
  final Shifts shifts;

  /// Every candidate tied at the top of [wins].
  List<Tally> get leaders {
    final top = wins.firstOrNull?.count;
    return [
      for (final tally in wins)
        if (tally.count == top) tally,
    ];
  }

  @override
  List<Object?> get props => [
    days,
    evenings,
    wins,
    currentStreak,
    recordStreak,
    duels,
    week,
    turnout,
    turnover,
    gainer,
    loser,
    shifts,
  ];
}
