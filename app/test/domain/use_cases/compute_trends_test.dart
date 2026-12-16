import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/domain/models/shifts.dart';
import 'package:votidien/domain/models/trends.dart';
import 'package:votidien/domain/use_cases/compute_trends.dart';
import 'package:votidien/domain/use_cases/rank_day.dart';

import '../../helpers/fixtures.dart';

/// Last by identifier, first by name: a tie must follow the name.
final Candidate zed = candidate('zed', name: 'Aaron Zed');
final Map<String, Candidate> people = {...candidatesById, zed.id: zed};

const noShifts = Shifts(day: null, daily: [], transfers: [], loyalty: []);

DayResult day(
  String date, {
  Map<String, int>? first,
  Map<String, int>? second,
}) {
  return rankDay(
    DayVotes(
      day: date,
      rounds: [
        if (first != null) RoundVotes(round: 1, votes: first),
        if (second != null) RoundVotes(round: 2, votes: second),
      ],
    ),
    people,
  );
}

/// An evening won by [winner] against [against].
DayResult won(String date, String winner, {String against = 'camille'}) {
  return day(date, second: {winner: 6, against: 4});
}

VoterFlow flow(String from, String to, int voters) {
  return VoterFlow(fromId: from, toId: to, voters: voters, shareTenths: 0);
}

Trends trendsOf(List<DayResult> days, {Shifts shifts = noShifts}) {
  return computeTrends(days, shifts, people);
}

void main() {
  group('evenings won', () {
    test('the most first, and only the evenings with a winner', () {
      final trends = trendsOf([
        won('2027-01-01', 'alix'),
        won('2027-01-02', 'basile'),
        won('2027-01-03', 'alix'),
        day('2027-01-04', first: {'alix': 3}),
      ]);

      expect(trends.days, 4);
      expect(trends.evenings, 3);
      expect(trends.wins, const [
        Tally(candidateId: 'alix', count: 2),
        Tally(candidateId: 'basile', count: 1),
      ]);
      expect(trends.leaders, const [Tally(candidateId: 'alix', count: 2)]);
    });

    test('a tie follows the names, and every leader is kept', () {
      final trends = trendsOf([
        won('2027-01-01', 'basile'),
        won('2027-01-02', 'zed'),
      ]);

      expect(trends.leaders, const [
        Tally(candidateId: 'zed', count: 1),
        Tally(candidateId: 'basile', count: 1),
      ]);
    });

    test('an unknown candidate is ordered by its identifier', () {
      final trends = computeTrends(
        [won('2027-01-01', 'ghost'), won('2027-01-02', 'alix')],
        noShifts,
        const {},
      );

      expect(trends.wins.map((tally) => tally.candidateId), ['alix', 'ghost']);
    });

    test('nothing closed has no leader', () {
      final trends = trendsOf(const []);

      expect(trends.days, 0);
      expect(trends.leaders, isEmpty);
    });
  });

  group('runs of evenings', () {
    test('the current run and the record', () {
      final trends = trendsOf([
        won('2027-01-01', 'alix'),
        won('2027-01-02', 'alix'),
        won('2027-01-03', 'alix'),
        won('2027-01-04', 'basile'),
        won('2027-01-05', 'basile'),
      ]);

      expect(
        trends.currentStreak,
        const Streak(candidateId: 'basile', evenings: 2, lastDay: '2027-01-05'),
      );
      expect(
        trends.recordStreak,
        const Streak(candidateId: 'alix', evenings: 3, lastDay: '2027-01-03'),
      );
    });

    test('an equalled record stays with the first', () {
      final trends = trendsOf([
        won('2027-01-01', 'alix'),
        won('2027-01-02', 'alix'),
        won('2027-01-03', 'basile'),
        won('2027-01-04', 'basile'),
      ]);

      expect(trends.recordStreak?.candidateId, 'alix');
      expect(trends.currentStreak?.candidateId, 'basile');
    });

    test('a record can be the run going on', () {
      final trends = trendsOf([
        won('2027-01-01', 'alix'),
        won('2027-01-02', 'basile'),
        won('2027-01-03', 'basile'),
      ]);

      expect(trends.recordStreak, trends.currentStreak);
      expect(trends.recordStreak?.evenings, 2);
    });

    test('a day without a winner does not break a run', () {
      final trends = trendsOf([
        won('2027-01-01', 'alix'),
        day('2027-01-02', first: {'alix': 1}),
        won('2027-01-03', 'alix'),
      ]);

      expect(trends.currentStreak?.evenings, 2);
    });

    test('a single evening is already a record', () {
      final trends = trendsOf([won('2027-01-01', 'alix')]);

      expect(
        trends.recordStreak,
        const Streak(candidateId: 'alix', evenings: 1, lastDay: '2027-01-01'),
      );
    });

    test('no evening, no run', () {
      final trends = trendsOf([
        day('2027-01-01', first: {'alix': 1}),
      ]);

      expect(trends.currentStreak, isNull);
      expect(trends.recordStreak, isNull);
    });
  });

  test('a duel counts for both of its candidates', () {
    final trends = trendsOf([
      won('2027-01-01', 'alix', against: 'basile'),
      won('2027-01-02', 'alix'),
    ]);

    expect(trends.duels, const [
      Tally(candidateId: 'alix', count: 2),
      Tally(candidateId: 'basile', count: 1),
      Tally(candidateId: 'camille', count: 1),
    ]);
  });

  group('the week', () {
    test('needs a first round at least a week older', () {
      final trends = trendsOf([
        day('2027-01-06', first: {'alix': 1}),
        day('2027-01-12', first: {'alix': 1}),
      ]);

      expect(trends.week, isNull);
    });

    test('compares with the latest first round a week older', () {
      final trends = trendsOf([
        day('2027-01-04', first: {'alix': 5, 'basile': 5}),
        day('2027-01-05', first: {'alix': 2, 'basile': 8}),
        day('2027-01-12', first: {'alix': 7, 'basile': 3}),
      ]);

      expect(
        trends.week,
        const WeekMoves(
          fromDay: '2027-01-05',
          fromVoters: 10,
          toDay: '2027-01-12',
          toVoters: 10,
          rise: ShareMove(candidateId: 'alix', fromTenths: 200, toTenths: 700),
          fall: ShareMove(
            candidateId: 'basile',
            fromTenths: 800,
            toTenths: 300,
          ),
        ),
      );
      expect(trends.week?.rise?.gapTenths, 500);
    });

    test('a candidate missing from a round counts for zero', () {
      final trends = trendsOf([
        day('2027-01-05', first: {'alix': 10}),
        day('2027-01-12', first: {'alix': 5, 'camille': 5}),
      ]);

      expect(trends.week?.rise?.candidateId, 'camille');
      expect(trends.week?.rise?.fromTenths, 0);
      expect(trends.week?.fall?.candidateId, 'alix');
    });

    test('the biggest fall wins over a smaller one', () {
      final trends = trendsOf([
        day('2027-01-05', first: {'alix': 5, 'basile': 4, 'camille': 1}),
        day('2027-01-12', first: {'alix': 4, 'basile': 1, 'camille': 5}),
      ]);

      expect(trends.week?.fall?.candidateId, 'basile');
      expect(trends.week?.fall?.gapTenths, -300);
    });

    test('a single tenth is already a move', () {
      final trends = trendsOf([
        day('2027-01-05', first: {'alix': 500, 'basile': 500}),
        day('2027-01-12', first: {'alix': 501, 'basile': 499}),
      ]);

      expect(
        trends.week?.rise,
        const ShareMove(candidateId: 'alix', fromTenths: 500, toTenths: 501),
      );
      expect(
        trends.week?.fall,
        const ShareMove(candidateId: 'basile', fromTenths: 500, toTenths: 499),
      );
    });

    test('nothing moved, nothing to show', () {
      final trends = trendsOf([
        day('2027-01-05', first: {'alix': 5, 'basile': 5}),
        day('2027-01-12', first: {'alix': 5, 'basile': 5}),
      ]);

      expect(trends.week?.rise, isNull);
      expect(trends.week?.fall, isNull);
    });

    test('equal moves follow the names', () {
      final trends = trendsOf([
        day('2027-01-05', first: {'camille': 10}),
        day('2027-01-12', first: {'basile': 5, 'zed': 5}),
      ]);

      expect(trends.week?.rise?.candidateId, 'zed');
    });

    test('a change of hour keeps the week whole', () {
      final trends = trendsOf([
        day('2027-03-26', first: {'alix': 1}),
        day('2027-04-02', first: {'alix': 1}),
      ]);

      expect(trends.week?.fromDay, '2027-03-26');
    });
  });

  group('turnout', () {
    test('the latest first round, and the first day of the record', () {
      final trends = trendsOf([
        day('2027-01-10', first: {'alix': 10}),
        day('2027-01-11', first: {'alix': 12}),
        day('2027-01-12', first: {'alix': 12}),
      ]);

      expect(
        trends.turnout,
        const Turnout(
          latestDay: '2027-01-12',
          latestVoters: 12,
          recordDay: '2027-01-11',
          recordVoters: 12,
        ),
      );
    });

    test('no first round, no turnout', () {
      expect(trendsOf([won('2027-01-01', 'alix')]).turnout, isNull);
    });
  });

  group('the daily flows', () {
    final shifts = Shifts(
      day: '2027-01-12',
      daily: [
        flow('alix', 'alix', 30),
        flow('alix', 'basile', 10),
        flow('basile', 'alix', 5),
        flow('basile', 'basile', 55),
      ],
      transfers: const [],
      loyalty: const [],
    );

    test('count the voters who changed their mind', () {
      final trends = trendsOf(const [], shifts: shifts);

      expect(
        trends.turnover,
        const Turnover(changed: 15, voters: 100, shareTenths: 150),
      );
      expect(trends.shifts, shifts);
    });

    test('give who gains the most and who loses the most', () {
      final trends = trendsOf(const [], shifts: shifts);

      expect(
        trends.gainer,
        const Balance(candidateId: 'basile', arrived: 10, left: 5),
      );
      expect(
        trends.loser,
        const Balance(candidateId: 'alix', arrived: 5, left: 10),
      );
      expect(trends.gainer?.net, 5);
    });

    test('equal gains follow the names', () {
      final trends = trendsOf(
        const [],
        shifts: Shifts(
          day: '2027-01-12',
          daily: [flow('alix', 'basile', 4), flow('alix', 'zed', 4)],
          transfers: const [],
          loyalty: const [],
        ),
      );

      expect(trends.gainer?.candidateId, 'zed');
      expect(trends.loser?.candidateId, 'alix');
    });

    Trends flowsOf(List<VoterFlow> daily) => trendsOf(
      const [],
      shifts: Shifts(
        day: '2027-01-12',
        daily: daily,
        transfers: const [],
        loyalty: const [],
      ),
    );

    test('voters coming from several candidates add up', () {
      final trends = flowsOf([
        flow('alix', 'camille', 3),
        flow('basile', 'camille', 2),
      ]);

      expect(
        trends.gainer,
        const Balance(candidateId: 'camille', arrived: 5, left: 0),
      );
      expect(
        trends.loser,
        const Balance(candidateId: 'alix', arrived: 0, left: 3),
      );
    });

    test('voters leaving for several candidates add up', () {
      final trends = flowsOf([
        flow('alix', 'basile', 3),
        flow('alix', 'camille', 2),
      ]);

      expect(
        trends.loser,
        const Balance(candidateId: 'alix', arrived: 0, left: 5),
      );
    });

    test('a single voter is a movement', () {
      final trends = flowsOf([flow('alix', 'basile', 1)]);

      expect(trends.gainer?.candidateId, 'basile');
      expect(trends.loser?.candidateId, 'alix');
    });

    test('as many voters won as lost is no movement', () {
      final trends = flowsOf([
        flow('alix', 'basile', 3),
        flow('basile', 'alix', 3),
      ]);

      expect(trends.gainer, isNull);
      expect(trends.loser, isNull);
    });

    test('voters who all stayed make no movement', () {
      final trends = trendsOf(
        const [],
        shifts: Shifts(
          day: '2027-01-12',
          daily: [flow('alix', 'alix', 4)],
          transfers: const [],
          loyalty: const [],
        ),
      );

      expect(trends.turnover?.shareTenths, 0);
      expect(trends.gainer, isNull);
      expect(trends.loser, isNull);
    });

    test('no flow, no turnover', () {
      expect(trendsOf(const []).turnover, isNull);
    });
  });
}
