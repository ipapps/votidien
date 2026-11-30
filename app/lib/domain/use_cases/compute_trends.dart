import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/domain/models/shifts.dart';
import 'package:votidien/domain/models/trends.dart';
import 'package:votidien/domain/use_cases/rank_day.dart';

/// How far back the week comparison looks, in days.
const _week = 7;

typedef _FirstRound = ({String day, RoundResult round});

/// The indicators of the Tendance tab, from the files already published. The
/// days are ordered from the oldest to the latest. Every ranking follows the
/// one order of the app, [compareContenders]: at equal numbers, the oldest,
/// then the name, so no identifier gives an advantage.
Trends computeTrends(
  List<DayResult> days,
  Shifts shifts,
  Map<String, Candidate> candidates,
) {
  final firsts = <_FirstRound>[
    for (final day in days)
      if (day.roundNumber(1) case final round?) (day: day.day, round: round),
  ];
  final (current, record) = _streaks(days);
  final (gainer, loser) = _balances(shifts.daily, candidates);
  return Trends(
    days: days.where((day) => day.rounds.isNotEmpty).length,
    evenings: days.where((day) => day.winnerId != null).length,
    wins: _tallies([for (final day in days) ?day.winnerId], candidates),
    currentStreak: current,
    recordStreak: record,
    duels: _tallies([
      for (final day in days)
        if (day.roundNumber(2) case final round?)
          for (final place in round.ranking) place.candidateId,
    ], candidates),
    week: _weekMoves(firsts, candidates),
    turnout: _turnout(firsts),
    turnover: _turnover(shifts.daily),
    gainer: gainer,
    loser: loser,
    shifts: shifts,
  );
}

/// The highest score first, then the order of the server for the ties.
int Function(T, T) _ranking<T>(
  int Function(T) score,
  String Function(T) id,
  Map<String, Candidate> candidates,
) {
  return (a, b) =>
      compareContenders(id(a), score(a), id(b), score(b), candidates);
}

T? _best<T>(
  Iterable<T> items,
  int Function(T) score,
  String Function(T) id,
  Map<String, Candidate> candidates,
) {
  return ([...items]..sort(_ranking(score, id, candidates))).firstOrNull;
}

List<Tally> _tallies(List<String> ids, Map<String, Candidate> candidates) {
  final counts = <String, int>{};
  for (final id in ids) {
    counts.update(id, (count) => count + 1, ifAbsent: () => 1);
  }
  return [
    for (final MapEntry(key: id, value: count) in counts.entries)
      Tally(candidateId: id, count: count),
  ]..sort(
    _ranking((tally) => tally.count, (tally) => tally.candidateId, candidates),
  );
}

/// The run that ends on the latest evening, and the longest run. A record
/// that is only equalled stays with the first to reach it.
(Streak?, Streak?) _streaks(List<DayResult> days) {
  Streak? run;
  Streak? record;
  for (final day in days) {
    final id = day.winnerId;
    if (id == null) continue;
    final evenings = switch (run) {
      Streak(:final candidateId, :final evenings) when candidateId == id =>
        evenings + 1,
      _ => 1,
    };
    final current = Streak(
      candidateId: id,
      evenings: evenings,
      lastDay: day.day,
    );
    if (evenings > (record?.evenings ?? 0)) record = current;
    run = current;
  }
  return (run, record);
}

/// The latest first round, against the latest one at least a week older.
WeekMoves? _weekMoves(
  List<_FirstRound> firsts,
  Map<String, Candidate> candidates,
) {
  final latest = firsts.lastOrNull;
  if (latest == null) return null;
  final limit = _utcDay(latest.day).subtract(const Duration(days: _week));
  final earlier = firsts
      .where((first) => !_utcDay(first.day).isAfter(limit))
      .lastOrNull;
  if (earlier == null) return null;

  final moves = [
    for (final id in {
      ...earlier.round.ranking.map((place) => place.candidateId),
      ...latest.round.ranking.map((place) => place.candidateId),
    })
      ShareMove(
        candidateId: id,
        fromTenths: _shareIn(earlier.round, id),
        toTenths: _shareIn(latest.round, id),
      ),
  ];
  String id(ShareMove move) => move.candidateId;
  return WeekMoves(
    fromDay: earlier.day,
    fromVoters: earlier.round.voters,
    toDay: latest.day,
    toVoters: latest.round.voters,
    rise: _best(
      moves.where((move) => move.gapTenths > 0),
      (move) => move.gapTenths,
      id,
      candidates,
    ),
    fall: _best(
      moves.where((move) => move.gapTenths < 0),
      (move) => -move.gapTenths,
      id,
      candidates,
    ),
  );
}

/// A candidate missing from a round had no vote in it.
int _shareIn(RoundResult round, String candidateId) {
  final place = round.ranking.where((p) => p.candidateId == candidateId);
  return place.firstOrNull?.shareTenths ?? 0;
}

/// Midnight in UTC, so that a change of hour never shortens a week.
DateTime _utcDay(String day) {
  final date = DateTime.parse(day);
  return DateTime.utc(date.year, date.month, date.day);
}

/// A record that is only equalled stays with the first day that reached it.
Turnout? _turnout(List<_FirstRound> firsts) {
  final latest = firsts.lastOrNull;
  if (latest == null) return null;
  var record = latest;
  for (final first in firsts.reversed) {
    if (first.round.voters >= record.round.voters) record = first;
  }
  return Turnout(
    latestDay: latest.day,
    latestVoters: latest.round.voters,
    recordDay: record.day,
    recordVoters: record.round.voters,
  );
}

Turnover? _turnover(List<VoterFlow> flows) {
  int sum(Iterable<VoterFlow> some) {
    return some.fold(0, (total, flow) => total + flow.voters);
  }

  final voters = sum(flows);
  if (voters == 0) return null;
  final changed = sum(flows.where((flow) => flow.fromId != flow.toId));
  return Turnover(
    changed: changed,
    voters: voters,
    shareTenths: shareTenthsOf(changed, voters),
  );
}

/// The candidate who gains the most voters, and the one who loses the most.
(Balance?, Balance?) _balances(
  List<VoterFlow> flows,
  Map<String, Candidate> candidates,
) {
  final arrived = <String, int>{};
  final left = <String, int>{};
  for (final VoterFlow(:fromId, :toId, :voters) in flows) {
    if (fromId == toId) continue;
    arrived.update(toId, (count) => count + voters, ifAbsent: () => voters);
    left.update(fromId, (count) => count + voters, ifAbsent: () => voters);
  }
  final balances = [
    for (final id in {...arrived.keys, ...left.keys})
      Balance(candidateId: id, arrived: arrived[id] ?? 0, left: left[id] ?? 0),
  ];
  String id(Balance balance) => balance.candidateId;
  return (
    _best(balances.where((b) => b.net > 0), (b) => b.net, id, candidates),
    _best(balances.where((b) => b.net < 0), (b) => -b.net, id, candidates),
  );
}
