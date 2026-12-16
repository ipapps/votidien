import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/shifts.dart';

import '../../helpers/equality.dart';

const _flow = VoterFlow(
  fromId: 'alix',
  toId: 'basile',
  voters: 12,
  shareTenths: 120,
);
const _loyalty = Loyalty(
  candidateId: 'alix',
  loyal: 30,
  voters: 40,
  shareTenths: 750,
);

void main() {
  group('each field tells two values apart', () {
    test('in a flow', () {
      expectEachFieldCounts(_flow, const [
        VoterFlow(
          fromId: 'camille',
          toId: 'basile',
          voters: 12,
          shareTenths: 120,
        ),
        VoterFlow(
          fromId: 'alix',
          toId: 'camille',
          voters: 12,
          shareTenths: 120,
        ),
        VoterFlow(fromId: 'alix', toId: 'basile', voters: 13, shareTenths: 120),
        VoterFlow(fromId: 'alix', toId: 'basile', voters: 12, shareTenths: 130),
      ]);
    });

    test('in a loyalty', () {
      expectEachFieldCounts(_loyalty, const [
        Loyalty(candidateId: 'basile', loyal: 30, voters: 40, shareTenths: 750),
        Loyalty(candidateId: 'alix', loyal: 31, voters: 40, shareTenths: 750),
        Loyalty(candidateId: 'alix', loyal: 30, voters: 41, shareTenths: 750),
        Loyalty(candidateId: 'alix', loyal: 30, voters: 40, shareTenths: 760),
      ]);
    });

    test('in the shifts', () {
      const base = Shifts(
        day: '2027-01-11',
        daily: [_flow],
        transfers: [_flow],
        loyalty: [_loyalty],
      );

      expectEachFieldCounts(base, const [
        Shifts(
          day: '2027-01-12',
          daily: [_flow],
          transfers: [_flow],
          loyalty: [_loyalty],
        ),
        Shifts(
          day: '2027-01-11',
          daily: [],
          transfers: [_flow],
          loyalty: [_loyalty],
        ),
        Shifts(
          day: '2027-01-11',
          daily: [_flow],
          transfers: [],
          loyalty: [_loyalty],
        ),
        Shifts(
          day: '2027-01-11',
          daily: [_flow],
          transfers: [_flow],
          loyalty: [],
        ),
      ]);
    });
  });
}
