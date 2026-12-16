import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/ballot_choice.dart';

void main() {
  test('a blank vote names nobody to the server', () {
    expect(const CandidateChoice('alix').candidateIdOrNull, 'alix');
    expect(const BlankChoice().candidateIdOrNull, isNull);
  });

  test('two choices are equal only for the same candidate', () {
    expect(const CandidateChoice('alix'), const CandidateChoice('alix'));
    expect(
      const CandidateChoice('basile'),
      isNot(const CandidateChoice('alix')),
    );
    expect(const BlankChoice(), isNot(const CandidateChoice('alix')));
  });
}
