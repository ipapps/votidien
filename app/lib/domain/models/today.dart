import 'package:equatable/equatable.dart';
import 'package:votidien/domain/models/reminder.dart';

enum AppStatus { active, silence, paused, finished }

class VotingHours extends Equatable {
  const VotingHours({
    required this.opens,
    required this.firstCloses,
    required this.secondCloses,
  });

  final String opens;
  final String firstCloses;
  final String secondCloses;

  @override
  List<Object> get props => [opens, firstCloses, secondCloses];
}

class OpenRound extends Equatable {
  const OpenRound({
    required this.round,
    required this.closesAt,
    required this.closesAtInstant,
  });

  final int round;

  /// The Paris time, as shown on screen.
  final String closesAt;

  /// Null only for a time that a clock change skips.
  final DateTime? closesAtInstant;

  @override
  List<Object?> get props => [round, closesAt, closesAtInstant];
}

class Duel extends Equatable {
  const Duel({required this.first, required this.second});

  final String first;
  final String second;

  List<String> get candidateIds => [first, second];

  @override
  List<Object> get props => [first, second];
}

class Closure extends Equatable {
  const Closure({required this.day, required this.round});

  final String day;
  final int round;

  @override
  List<Object> get props => [day, round];
}

/// Where the day stands, as the server sees it.
class Today extends Equatable {
  const Today({
    required this.day,
    required this.status,
    required this.duelOnly,
    required this.hours,
    required this.openRound,
    required this.duel,
    required this.lastClosure,
    required this.serverTime,
    required this.reminders,
  });

  final String day;
  final AppStatus status;

  /// True between the two real rounds, when only the finalists remain.
  final bool duelOnly;
  final VotingHours hours;
  final OpenRound? openRound;
  final Duel? duel;
  final Closure? lastClosure;

  /// The server decides what time it is, whatever the phone says.
  final DateTime serverTime;

  /// The moments of the coming days, without the days of silence.
  final List<Reminder> reminders;

  /// When the open round closes, in the clock of the phone. [deviceNow] is
  /// the moment this file was read.
  DateTime? deadline(DateTime deviceNow) {
    return openRound?.closesAtInstant?.add(deviceNow.difference(serverTime));
  }

  @override
  List<Object?> get props => [
    day,
    status,
    duelOnly,
    hours,
    openRound,
    duel,
    lastClosure,
    serverTime,
    reminders,
  ];
}

/// The participation of the open round, and never a score.
class Live extends Equatable {
  const Live({required this.round, required this.voters});

  final int? round;
  final int voters;

  @override
  List<Object?> get props => [round, voters];
}

/// What the voter has done today, never for whom.
class MyDay extends Equatable {
  const MyDay({
    required this.votedRound1,
    required this.votedRound2,
    required this.renewing,
    this.renewalEndsAt,
  });

  final bool votedRound1;
  final bool votedRound2;
  final bool renewing;

  /// When the renewal is over, after the last closing of its last day.
  final DateTime? renewalEndsAt;

  bool hasVoted(int round) => round == 1 ? votedRound1 : votedRound2;

  /// Whether nothing is left to do in this round. A renewal votes by itself,
  /// but the duel only renews a candidate who is in it, which nobody knows
  /// here: the second round always keeps its button.
  bool isDone(int round) => hasVoted(round) || (renewing && round == 1);

  /// Whether the live count of voters may already hold this one: it counts a
  /// renewal from the opening. In the duel only the server knows.
  bool mayBeCounted(int round) => hasVoted(round) || renewing;

  @override
  List<Object?> get props => [
    votedRound1,
    votedRound2,
    renewing,
    renewalEndsAt,
  ];
}
