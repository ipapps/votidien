import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/candidate_record.dart';
import 'package:votidien/domain/models/shifts.dart';

import '../../helpers/equality.dart';

const _place = RoundPlace(
  day: '2027-01-11',
  shareTenths: 600,
  rank: 1,
  voters: 10,
);

VoterFlow _flow(String to, int voters) {
  return VoterFlow(fromId: 'alix', toId: to, voters: voters, shareTenths: 0);
}

const _loyalty = Loyalty(
  candidateId: 'alix',
  loyal: 30,
  voters: 40,
  shareTenths: 750,
);

/// A record with every field set, so that each one can be changed alone.
CandidateRecord fullRecord({
  int latestShare = 600,
  List<String> evenings = const ['2027-01-11'],
  List<int> shares = const [600],
  int duels = 1,
  int duelEvenings = 2,
  int wins = 1,
  String flowsDay = '2027-01-11',
  int stayed = 8,
  int departed = 3,
  int arrivals = 4,
  int loyal = 30,
}) {
  return CandidateRecord(
    latest: RoundPlace(
      day: '2027-01-11',
      shareTenths: latestShare,
      rank: 1,
      voters: 10,
    ),
    evenings: evenings,
    shares: shares,
    duels: duels,
    duelEvenings: duelEvenings,
    wins: wins,
    flowsDay: flowsDay,
    stayed: _flow('alix', stayed),
    departures: [_flow('basile', departed)],
    arrivals: arrivals,
    loyalty: Loyalty(
      candidateId: 'alix',
      loyal: loyal,
      voters: 40,
      shareTenths: 750,
    ),
  );
}

CandidateRecord _flowsOnly({
  required VoterFlow? stayed,
  required List<VoterFlow> departures,
}) {
  return CandidateRecord(
    latest: null,
    evenings: const [],
    shares: const [],
    duels: 0,
    duelEvenings: 0,
    wins: 0,
    flowsDay: '2027-01-11',
    stayed: stayed,
    departures: departures,
    arrivals: 0,
    loyalty: _loyalty,
  );
}

void main() {
  test('the voters leaving are those who stayed and those who went', () {
    final record = _flowsOnly(
      stayed: _flow('alix', 8),
      departures: [_flow('basile', 3), _flow('camille', 2)],
    );

    expect(record.leaving, 13);
  });

  test('without anyone who stayed, only the departures count', () {
    final record = _flowsOnly(
      stayed: null,
      departures: [_flow('basile', 3), _flow('camille', 2)],
    );

    expect(record.leaving, 5);
    expect(_flowsOnly(stayed: null, departures: const []).leaving, 0);
  });

  group('each field tells two values apart', () {
    test('in a place', () {
      expectEachFieldCounts(_place, const [
        RoundPlace(day: '2027-01-12', shareTenths: 600, rank: 1, voters: 10),
        RoundPlace(day: '2027-01-11', shareTenths: 700, rank: 1, voters: 10),
        RoundPlace(day: '2027-01-11', shareTenths: 600, rank: null, voters: 10),
        RoundPlace(day: '2027-01-11', shareTenths: 600, rank: 1, voters: 11),
      ]);
    });

    test('in a record', () {
      expect(fullRecord(), fullRecord());
      expectEachFieldCounts(fullRecord(), [
        fullRecord(latestShare: 500),
        fullRecord(evenings: const ['2027-01-12']),
        fullRecord(shares: const [500]),
        fullRecord(duels: 2),
        fullRecord(duelEvenings: 3),
        fullRecord(wins: 2),
        fullRecord(flowsDay: '2027-01-12'),
        fullRecord(stayed: 9),
        fullRecord(departed: 4),
        fullRecord(arrivals: 5),
        fullRecord(loyal: 31),
      ]);
    });
  });
}
