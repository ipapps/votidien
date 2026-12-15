import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/candidate_record.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/domain/models/shifts.dart';
import 'package:votidien/domain/use_cases/compute_candidate_record.dart';
import 'package:votidien/domain/use_cases/rank_day.dart';

import '../../helpers/fixtures.dart';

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
        if (first != null) RoundVotes(round: 1, votes: first, blank: 2),
        if (second != null) RoundVotes(round: 2, votes: second),
      ],
    ),
    candidatesById,
  );
}

VoterFlow flow(String from, String to, int voters, [int share = 0]) {
  return VoterFlow(
    fromId: from,
    toId: to,
    voters: voters,
    shareTenths: share,
  );
}

void main() {
  test('nothing closed yet, nothing to say', () {
    final record = computeCandidateRecord('alix', const [], noShifts, {});

    expect(record.latest, isNull);
    expect(record.evenings, isEmpty);
    expect(record.shares, isEmpty);
    expect((record.duels, record.duelEvenings, record.wins), (0, 0, 0));
    expect(record.flowsDay, isNull);
    expect(record.stayed, isNull);
    expect(record.departures, isEmpty);
    expect(record.arrivals, 0);
    expect(record.leaving, 0);
    expect(record.loyalty, isNull);
  });

  test('the last first round gives the share, the rank and the voters', () {
    final days = [
      day('2027-01-10', first: {'alix': 1, 'basile': 3}),
      day('2027-01-11', first: {'alix': 6, 'basile': 3, 'camille': 1}),
    ];

    final record = computeCandidateRecord('basile', days, noShifts, {});

    expect(
      record.latest,
      const RoundPlace(
        day: '2027-01-11',
        shareTenths: 300,
        rank: 2,
        voters: 12,
      ),
    );
  });

  test('the first of the round has rank 1', () {
    final days = [
      day('2027-01-11', first: {'alix': 6, 'basile': 3}),
    ];

    final record = computeCandidateRecord('alix', days, noShifts, {});

    expect(record.latest?.rank, 1);
  });

  test('a candidate nobody chose has no rank and a share of zero', () {
    final days = [
      day('2027-01-11', first: {'alix': 6}),
    ];

    final record = computeCandidateRecord('camille', days, noShifts, {});

    expect(record.latest?.rank, isNull);
    expect(record.latest?.shareTenths, 0);
    expect(record.shares, [0]);
  });

  test('the curve keeps the last fourteen first rounds, oldest first', () {
    final days = [
      for (var date = 1; date <= 20; date++)
        day(
          '2027-01-${date.toString().padLeft(2, '0')}',
          first: {'alix': date, 'basile': 20 - date},
        ),
      // A day with only a duel has no point on the curve.
      day('2027-01-21', second: {'alix': 1, 'basile': 1}),
    ];

    final record = computeCandidateRecord('alix', days, noShifts, {});

    expect(record.evenings, hasLength(14));
    expect(record.evenings.first, '2027-01-07');
    expect(record.evenings.last, '2027-01-20');
    expect(record.shares.first, 350);
    expect(record.shares.last, 1000);
    expect(record.latest?.day, '2027-01-20');
  });

  test('counts the duels reached and the evenings won', () {
    final days = [
      day('2027-01-10', second: {'alix': 6, 'basile': 4}),
      day('2027-01-11', second: {'basile': 6, 'camille': 4}),
      day('2027-01-12', second: {'basile': 3, 'alix': 7}),
      day('2027-01-13', first: {'alix': 1}),
    ];

    final alix = computeCandidateRecord('alix', days, noShifts, {});
    final camille = computeCandidateRecord('camille', days, noShifts, {});

    expect((alix.duels, alix.duelEvenings, alix.wins), (2, 3, 2));
    expect((camille.duels, camille.duelEvenings, camille.wins), (1, 3, 0));
  });

  test('the flows of the candidate, the most voters first', () {
    final shifts = Shifts(
      day: '2027-01-11',
      daily: [
        flow('alix', 'alix', 30, 600),
        flow('alix', 'basile', 5, 100),
        flow('alix', 'camille', 15, 300),
        flow('basile', 'alix', 4),
        flow('camille', 'alix', 2),
        flow('basile', 'camille', 9),
      ],
      transfers: const [],
      loyalty: const [
        Loyalty(candidateId: 'basile', loyal: 1, voters: 2, shareTenths: 500),
        Loyalty(candidateId: 'alix', loyal: 20, voters: 40, shareTenths: 500),
      ],
    );

    final record = computeCandidateRecord(
      'alix',
      const [],
      shifts,
      candidatesById,
    );

    expect(record.flowsDay, '2027-01-11');
    expect(record.stayed, flow('alix', 'alix', 30, 600));
    expect(record.departures, [
      flow('alix', 'camille', 15, 300),
      flow('alix', 'basile', 5, 100),
    ]);
    expect(record.leaving, 50);
    expect(record.arrivals, 6);
    expect(record.loyalty?.voters, 40);
  });

  test('equal departures follow the one order of the app', () {
    final younger = candidate('young', birthDate: DateTime(1990));
    final older = candidate('old', birthDate: DateTime(1950));
    final shifts = Shifts(
      day: '2027-01-11',
      daily: [flow('alix', 'young', 3), flow('alix', 'old', 3)],
      transfers: const [],
      loyalty: const [],
    );

    final record = computeCandidateRecord('alix', const [], shifts, {
      younger.id: younger,
      older.id: older,
    });

    expect(record.departures.map((flow) => flow.toId), ['old', 'young']);
    expect(record.stayed, isNull);
  });
}
