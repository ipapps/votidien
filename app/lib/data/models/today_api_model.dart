import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/reminder.dart';
import 'package:votidien/domain/models/today.dart';

/// The version of the public files this app can read. Raising it on the server
/// sends every older app to the update screen.
const supportedContract = 1;

const Map<String, AppStatus> _statuses = {
  'actif': AppStatus.active,
  'silence': AppStatus.silence,
  'pause': AppStatus.paused,
  'termine': AppStatus.finished,
};

const Map<String, ReminderKind> _reminderKinds = {
  'vote_opens': ReminderKind.voteOpens,
  'duel_opens': ReminderKind.duelOpens,
  'first_results': ReminderKind.firstResults,
  'day_results': ReminderKind.dayResults,
};

class TodayApiModel {
  const TodayApiModel(this.today);

  /// Reads the contract first: a newer file may not parse below.
  factory TodayApiModel.fromJson(
    Map<String, dynamic> json, {
    required DateTime serverTime,
  }) {
    if (json['contract'] case final int contract
        when contract > supportedContract) {
      throw const UpdateRequired();
    }
    return switch (json) {
      {
        'day': final String day,
        'status': final String status,
        'duel_only': final bool duelOnly,
        'hours': {
          'opens': final String opens,
          'first_closes': final String firstCloses,
          'second_closes': final String secondCloses,
        },
        'open_round': final Map<String, dynamic>? openRound,
        'duel': final Map<String, dynamic>? duel,
        'last_closure': final Map<String, dynamic>? lastClosure,
        'reminders': final List<dynamic> reminders,
      } =>
        TodayApiModel(
          Today(
            day: day,
            status: _status(status),
            duelOnly: duelOnly,
            hours: VotingHours(
              opens: opens,
              firstCloses: firstCloses,
              secondCloses: secondCloses,
            ),
            openRound: openRound == null ? null : _openRound(openRound),
            duel: duel == null ? null : _duel(duel),
            lastClosure: lastClosure == null ? null : _closure(lastClosure),
            serverTime: serverTime,
            reminders: reminders
                .cast<Map<String, dynamic>>()
                .map(_reminder)
                .nonNulls
                .toList(),
          ),
        ),
      _ => throw const FormatException('today'),
    };
  }

  final Today today;

  /// A kind this version does not know is skipped: a missing reminder is
  /// better than an unreadable day.
  static Reminder? _reminder(Map<String, dynamic> json) {
    return switch (json) {
      {'at': final String at, 'kind': final String kind} =>
        _reminderKinds.containsKey(kind)
            ? Reminder(at: DateTime.parse(at), kind: _reminderKinds[kind]!)
            : null,
      _ => throw const FormatException('reminder'),
    };
  }

  static AppStatus _status(String name) {
    return _statuses[name] ?? (throw const FormatException('status'));
  }

  static OpenRound _openRound(Map<String, dynamic> json) {
    return switch (json) {
      {
        'round': final int round,
        'closes_at': final String closesAt,
        'closes_at_utc': final String? closesAtUtc,
      } =>
        OpenRound(
          round: round,
          closesAt: closesAt,
          closesAtInstant: closesAtUtc == null
              ? null
              : DateTime.parse(closesAtUtc),
        ),
      _ => throw const FormatException('open round'),
    };
  }

  static Duel _duel(Map<String, dynamic> json) {
    return switch (json) {
      {'first': final String first, 'second': final String second} => Duel(
        first: first,
        second: second,
      ),
      _ => throw const FormatException('duel'),
    };
  }

  static Closure _closure(Map<String, dynamic> json) {
    return switch (json) {
      {'day': final String day, 'round': final int round} => Closure(
        day: day,
        round: round,
      ),
      _ => throw const FormatException('closure'),
    };
  }
}

class LiveApiModel {
  const LiveApiModel(this.live);

  factory LiveApiModel.fromJson(Map<String, dynamic> json) {
    return switch (json) {
      {'round': final int? round, 'voters': final int voters} => LiveApiModel(
        Live(round: round, voters: voters),
      ),
      _ => throw const FormatException('live'),
    };
  }

  final Live live;
}

class MyDayApiModel {
  const MyDayApiModel(this.myDay);

  factory MyDayApiModel.fromJson(Map<String, dynamic> json) {
    return switch (json) {
      {
        'votedRound1': final bool votedRound1,
        'votedRound2': final bool votedRound2,
        'renewing': final bool renewing,
        'renewalEndsAt': final String? renewalEndsAt,
      } =>
        MyDayApiModel(
          MyDay(
            votedRound1: votedRound1,
            votedRound2: votedRound2,
            renewing: renewing,
            renewalEndsAt: renewalEndsAt == null
                ? null
                : DateTime.parse(renewalEndsAt),
          ),
        ),
      _ => throw const FormatException('my day'),
    };
  }

  final MyDay myDay;
}
