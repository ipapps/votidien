import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/domain/use_cases/rank_day.dart';

import '../../helpers/fixtures.dart';

Candidate _born(String id, int year, {String? name}) {
  final base = candidate(id, name: name);
  return Candidate(
    id: base.id,
    name: base.name,
    sex: base.sex,
    birthDate: DateTime(year),
    party: base.party,
    logoUrl: base.logoUrl,
    photoUrl: base.photoUrl,
    programUrl: base.programUrl,
    active: base.active,
  );
}

DayVotes _day(List<RoundVotes> rounds) {
  return DayVotes(day: '2027-01-12', rounds: rounds);
}

List<String> _order(RoundResult round) {
  return [for (final place in round.ranking) place.candidateId];
}

void main() {
  test('ranks by votes and counts every voter', () {
    final day = rankDay(
      _day(const [
        RoundVotes(round: 1, votes: {'a': 1, 'b': 3, 'c': 2}),
      ]),
      const {},
    );

    expect(day.day, '2027-01-12');
    final round = day.roundNumber(1)!;
    expect(_order(round), ['b', 'c', 'a']);
    expect(round.voters, 6);
    expect(round.ranking.first.votes, 3);
  });

  test('a blank vote counts among the voters, not in the shares', () {
    final day = rankDay(
      _day(const [
        RoundVotes(round: 1, votes: {'a': 3, 'b': 1}, blank: 4),
      ]),
      const {},
    );

    final round = day.roundNumber(1)!;
    expect(round.voters, 8);
    expect(round.blankVotes, 4);
    expect([for (final place in round.ranking) place.shareTenths], [750, 250]);
  });

  test('a share is rounded like on the server', () {
    final round = rankDay(
      _day(const [
        RoundVotes(round: 1, votes: {'a': 2, 'b': 1}),
      ]),
      const {},
    ).roundNumber(1)!;

    expect(round.ranking.first.shareTenths, 667);
    expect(round.ranking.last.shareTenths, 333);
  });

  test('half a tenth is rounded up', () {
    final round = rankDay(
      _day(const [
        RoundVotes(round: 1, votes: {'a': 15, 'b': 1}),
      ]),
      const {},
    ).roundNumber(1)!;

    expect(round.ranking.first.shareTenths, 938);
    expect(round.ranking.last.shareTenths, 63);
  });

  test('a round without any vote has empty shares', () {
    final round = rankDay(
      _day(const [
        RoundVotes(round: 1, votes: {'a': 0}),
      ]),
      const {},
    ).roundNumber(1)!;

    expect(round.ranking.single.shareTenths, 0);
  });

  test('a tie goes to the oldest', () {
    final round = rankDay(
      _day(const [
        RoundVotes(round: 1, votes: {'young': 2, 'old': 2}),
      ]),
      {'young': _born('young', 1980), 'old': _born('old', 1950)},
    ).roundNumber(1)!;

    expect(_order(round), ['old', 'young']);
  });

  test('the same age falls back on the name', () {
    final round = rankDay(
      _day(const [
        RoundVotes(round: 1, votes: {'a': 2, 'b': 2}),
      ]),
      {
        'a': _born('a', 1970, name: 'Zoé'),
        'b': _born('b', 1970, name: 'Alix'),
      },
    ).roundNumber(1)!;

    expect(_order(round), ['b', 'a']);
  });

  test('a candidate missing from the list keeps a stable place', () {
    final round = rankDay(
      _day(const [
        RoundVotes(round: 1, votes: {'b': 2, 'a': 2}),
      ]),
      {'a': _born('a', 1970)},
    ).roundNumber(1)!;

    expect(_order(round), ['a', 'b']);
  });

  test('the winner is the first of the second round', () {
    final day = rankDay(
      _day(const [
        RoundVotes(round: 1, votes: {'a': 5, 'b': 1}),
        RoundVotes(round: 2, votes: {'a': 1, 'b': 5}),
      ]),
      const {},
    );

    expect(day.winnerId, 'b');
  });

  test('there is no winner before the second round closes', () {
    final day = rankDay(
      _day(const [
        RoundVotes(round: 1, votes: {'a': 5}),
      ]),
      const {},
    );

    expect(day.winnerId, isNull);
  });
}
