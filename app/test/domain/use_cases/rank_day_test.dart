import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/candidate.dart';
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

/// The candidates of [votes], in the order of the server.
List<String> _order(Map<String, int> votes, Map<String, Candidate> people) {
  return votes.keys.toList()
    ..sort((a, b) => compareContenders(a, votes[a]!, b, votes[b]!, people));
}

void main() {
  test('the most votes come first', () {
    expect(_order({'a': 1, 'b': 3, 'c': 2}, const {}), ['b', 'c', 'a']);
  });

  test('a tie goes to the oldest', () {
    expect(
      _order(
        {'young': 2, 'old': 2},
        {'young': _born('young', 1980), 'old': _born('old', 1950)},
      ),
      ['old', 'young'],
    );
  });

  test('the same age falls back on the name', () {
    expect(
      _order(
        {'a': 2, 'b': 2},
        {
          'a': _born('a', 1970, name: 'Zoé'),
          'b': _born('b', 1970, name: 'Alix'),
        },
      ),
      ['b', 'a'],
    );
  });

  test('a candidate missing from the list keeps a stable place', () {
    expect(_order({'b': 2, 'a': 2}, {'a': _born('a', 1970)}), ['a', 'b']);
  });

  test('a share is rounded like on the server', () {
    expect(shareTenthsOf(2, 3), 667);
    expect(shareTenthsOf(1, 3), 333);
  });

  test('half a tenth is rounded up', () {
    expect(shareTenthsOf(15, 16), 938);
    expect(shareTenthsOf(1, 16), 63);
  });

  test('nobody counted, no share', () {
    expect(shareTenthsOf(0, 0), 0);
  });
}
