import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/domain/models/today.dart';

import '../../helpers/equality.dart';

const _place = Place(candidateId: 'alix', votes: 6, shareTenths: 600);
const _first = RoundResult(round: 1, voters: 10, ranking: [_place]);
const _second = RoundResult(round: 2, voters: 8, ranking: [_place]);

void main() {
  test('a round without blank votes counts none', () {
    expect(const RoundResult(round: 1, voters: 0, ranking: []).blankVotes, 0);
    expect(const RoundVotes(round: 1, votes: {}).blank, 0);
  });

  test('a day finds its rounds by number', () {
    const day = DayResult(
      day: '2027-01-11',
      winnerId: 'alix',
      rounds: [_first, _second],
    );

    expect(day.roundNumber(1), same(_first));
    expect(day.roundNumber(2), same(_second));
    expect(day.roundNumber(3), isNull);
  });

  test('a day holds a closure once the file has its round', () {
    const day = DayResult(day: '2027-01-11', winnerId: null, rounds: [_first]);

    expect(day.holds(const Closure(day: '2027-01-11', round: 1)), isTrue);
    expect(day.holds(const Closure(day: '2027-01-11', round: 2)), isFalse);
    expect(day.holds(const Closure(day: '2027-01-12', round: 1)), isFalse);
  });

  group('each field tells two values apart', () {
    test('in a place', () {
      expectEachFieldCounts(_place, const [
        Place(candidateId: 'basile', votes: 6, shareTenths: 600),
        Place(candidateId: 'alix', votes: 7, shareTenths: 600),
        Place(candidateId: 'alix', votes: 6, shareTenths: 700),
      ]);
    });

    test('in a round', () {
      const base = RoundResult(
        round: 1,
        voters: 10,
        ranking: [_place],
        blankVotes: 1,
      );

      expectEachFieldCounts(base, const [
        RoundResult(round: 2, voters: 10, ranking: [_place], blankVotes: 1),
        RoundResult(round: 1, voters: 11, ranking: [_place], blankVotes: 1),
        RoundResult(round: 1, voters: 10, ranking: [], blankVotes: 1),
        RoundResult(round: 1, voters: 10, ranking: [_place], blankVotes: 2),
      ]);
    });

    test('in a day', () {
      const base = DayResult(
        day: '2027-01-11',
        winnerId: 'alix',
        rounds: [_first],
      );

      expectEachFieldCounts(base, const [
        DayResult(day: '2027-01-12', winnerId: 'alix', rounds: [_first]),
        DayResult(day: '2027-01-11', winnerId: null, rounds: [_first]),
        DayResult(day: '2027-01-11', winnerId: 'alix', rounds: [_second]),
      ]);
    });

    test('in the votes of a round', () {
      const base = RoundVotes(round: 1, votes: {'alix': 6}, blank: 1);

      expectEachFieldCounts(base, const [
        RoundVotes(round: 2, votes: {'alix': 6}, blank: 1),
        RoundVotes(round: 1, votes: {'alix': 7}, blank: 1),
        RoundVotes(round: 1, votes: {'alix': 6}, blank: 2),
      ]);
    });

    test('in the votes of a day', () {
      const round = RoundVotes(round: 1, votes: {'alix': 6});
      const base = DayVotes(day: '2027-01-11', rounds: [round]);

      expectEachFieldCounts(base, const [
        DayVotes(day: '2027-01-12', rounds: [round]),
        DayVotes(day: '2027-01-11', rounds: []),
      ]);
    });
  });
}
