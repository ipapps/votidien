import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/shifts.dart';
import 'package:votidien/domain/models/trends.dart';

import '../../helpers/equality.dart';

const _noShifts = Shifts(day: null, daily: [], transfers: [], loyalty: []);

const _alixTwice = Tally(candidateId: 'alix', count: 2);
const _streak = Streak(candidateId: 'alix', evenings: 2, lastDay: '2027-01-11');
const _move = ShareMove(candidateId: 'alix', fromTenths: 200, toTenths: 300);
const _week = WeekMoves(
  fromDay: '2027-01-04',
  fromVoters: 10,
  toDay: '2027-01-11',
  toVoters: 12,
  rise: _move,
  fall: _move,
);
const _turnout = Turnout(
  latestDay: '2027-01-11',
  latestVoters: 12,
  recordDay: '2027-01-09',
  recordVoters: 15,
);
const _turnover = Turnover(changed: 3, voters: 12, shareTenths: 250);
const _balance = Balance(candidateId: 'alix', arrived: 5, left: 2);

/// Trends with every field set, so that each one can be changed alone.
Trends fullTrends({
  int days = 4,
  int evenings = 3,
  List<Tally> wins = const [_alixTwice],
  Streak currentStreak = _streak,
  Streak recordStreak = _streak,
  List<Tally> duels = const [_alixTwice],
  WeekMoves week = _week,
  Turnout turnout = _turnout,
  Turnover turnover = _turnover,
  Balance gainer = _balance,
  Balance loser = _balance,
  Shifts shifts = _noShifts,
}) {
  return Trends(
    days: days,
    evenings: evenings,
    wins: wins,
    currentStreak: currentStreak,
    recordStreak: recordStreak,
    duels: duels,
    week: week,
    turnout: turnout,
    turnover: turnover,
    gainer: gainer,
    loser: loser,
    shifts: shifts,
  );
}

void main() {
  test('a move is the share it reached minus the share it left', () {
    expect(_move.gapTenths, 100);
    expect(
      const ShareMove(
        candidateId: 'alix',
        fromTenths: 300,
        toTenths: 200,
      ).gapTenths,
      -100,
    );
  });

  test('a balance is the voters who came minus those who left', () {
    expect(_balance.net, 3);
    expect(
      const Balance(candidateId: 'alix', arrived: 2, left: 5).net,
      -3,
    );
  });

  test('the leaders are every candidate tied at the top', () {
    const basileTwice = Tally(candidateId: 'basile', count: 2);
    const camilleOnce = Tally(candidateId: 'camille', count: 1);

    expect(
      fullTrends(wins: const [_alixTwice, basileTwice, camilleOnce]).leaders,
      const [_alixTwice, basileTwice],
    );
    expect(fullTrends(wins: const []).leaders, isEmpty);
  });

  group('each field tells two values apart', () {
    test('in a tally', () {
      expectEachFieldCounts(_alixTwice, const [
        Tally(candidateId: 'basile', count: 2),
        Tally(candidateId: 'alix', count: 3),
      ]);
    });

    test('in a run', () {
      expectEachFieldCounts(_streak, const [
        Streak(candidateId: 'basile', evenings: 2, lastDay: '2027-01-11'),
        Streak(candidateId: 'alix', evenings: 3, lastDay: '2027-01-11'),
        Streak(candidateId: 'alix', evenings: 2, lastDay: '2027-01-12'),
      ]);
    });

    test('in a move', () {
      expectEachFieldCounts(_move, const [
        ShareMove(candidateId: 'basile', fromTenths: 200, toTenths: 300),
        ShareMove(candidateId: 'alix', fromTenths: 100, toTenths: 300),
        ShareMove(candidateId: 'alix', fromTenths: 200, toTenths: 400),
      ]);
    });

    test('in the week', () {
      const other = ShareMove(
        candidateId: 'basile',
        fromTenths: 200,
        toTenths: 300,
      );

      expectEachFieldCounts(_week, const [
        WeekMoves(
          fromDay: '2027-01-03',
          fromVoters: 10,
          toDay: '2027-01-11',
          toVoters: 12,
          rise: _move,
          fall: _move,
        ),
        WeekMoves(
          fromDay: '2027-01-04',
          fromVoters: 11,
          toDay: '2027-01-11',
          toVoters: 12,
          rise: _move,
          fall: _move,
        ),
        WeekMoves(
          fromDay: '2027-01-04',
          fromVoters: 10,
          toDay: '2027-01-12',
          toVoters: 12,
          rise: _move,
          fall: _move,
        ),
        WeekMoves(
          fromDay: '2027-01-04',
          fromVoters: 10,
          toDay: '2027-01-11',
          toVoters: 13,
          rise: _move,
          fall: _move,
        ),
        WeekMoves(
          fromDay: '2027-01-04',
          fromVoters: 10,
          toDay: '2027-01-11',
          toVoters: 12,
          rise: other,
          fall: _move,
        ),
        WeekMoves(
          fromDay: '2027-01-04',
          fromVoters: 10,
          toDay: '2027-01-11',
          toVoters: 12,
          rise: _move,
          fall: other,
        ),
      ]);
    });

    test('in the turnout', () {
      expectEachFieldCounts(_turnout, const [
        Turnout(
          latestDay: '2027-01-12',
          latestVoters: 12,
          recordDay: '2027-01-09',
          recordVoters: 15,
        ),
        Turnout(
          latestDay: '2027-01-11',
          latestVoters: 13,
          recordDay: '2027-01-09',
          recordVoters: 15,
        ),
        Turnout(
          latestDay: '2027-01-11',
          latestVoters: 12,
          recordDay: '2027-01-08',
          recordVoters: 15,
        ),
        Turnout(
          latestDay: '2027-01-11',
          latestVoters: 12,
          recordDay: '2027-01-09',
          recordVoters: 16,
        ),
      ]);
    });

    test('in the turnover', () {
      expectEachFieldCounts(_turnover, const [
        Turnover(changed: 4, voters: 12, shareTenths: 250),
        Turnover(changed: 3, voters: 13, shareTenths: 250),
        Turnover(changed: 3, voters: 12, shareTenths: 260),
      ]);
    });

    test('in a balance', () {
      expectEachFieldCounts(_balance, const [
        Balance(candidateId: 'basile', arrived: 5, left: 2),
        Balance(candidateId: 'alix', arrived: 6, left: 2),
        Balance(candidateId: 'alix', arrived: 5, left: 3),
      ]);
    });

    test('in the trends', () {
      const otherStreak = Streak(
        candidateId: 'basile',
        evenings: 1,
        lastDay: '2027-01-11',
      );
      const otherBalance = Balance(candidateId: 'basile', arrived: 1, left: 4);

      expect(fullTrends(), fullTrends());
      expectEachFieldCounts(fullTrends(), [
        fullTrends(days: 5),
        fullTrends(evenings: 2),
        fullTrends(wins: const []),
        fullTrends(currentStreak: otherStreak),
        fullTrends(recordStreak: otherStreak),
        fullTrends(duels: const []),
        fullTrends(
          week: const WeekMoves(
            fromDay: '2027-01-04',
            fromVoters: 10,
            toDay: '2027-01-11',
            toVoters: 12,
            rise: null,
            fall: null,
          ),
        ),
        fullTrends(
          turnout: const Turnout(
            latestDay: '2027-01-11',
            latestVoters: 12,
            recordDay: '2027-01-11',
            recordVoters: 12,
          ),
        ),
        fullTrends(
          turnover: const Turnover(changed: 0, voters: 12, shareTenths: 0),
        ),
        fullTrends(gainer: otherBalance),
        fullTrends(loser: otherBalance),
        fullTrends(
          shifts: const Shifts(
            day: '2027-01-11',
            daily: [],
            transfers: [],
            loyalty: [],
          ),
        ),
      ]);
    });
  });
}
