import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/domain/use_cases/rank_day.dart';
import 'package:votidien/ui/features/results/bloc/results_bloc.dart';

import '../../../../helpers/fixtures.dart';

void main() {
  late MockResultsRepository resultsRepository;
  late MockCandidateRepository candidateRepository;

  const votes = DayVotes(
    day: '2027-01-11',
    rounds: [
      RoundVotes(round: 2, votes: {'alix': 6, 'basile': 4}),
    ],
  );

  setUp(() {
    resultsRepository = MockResultsRepository();
    candidateRepository = MockCandidateRepository();
    when(
      candidateRepository.getCandidatesById,
    ).thenAnswer((_) async => candidatesById);
  });

  ResultsBloc build() {
    return ResultsBloc(
      resultsRepository: resultsRepository,
      candidateRepository: candidateRepository,
    );
  }

  blocTest<ResultsBloc, ResultsState>(
    'loads the day',
    setUp: () => when(
      () => resultsRepository.getDay('2027-01-11'),
    ).thenAnswer((_) async => votes),
    build: build,
    act: (bloc) => bloc.add(const ResultsRequested('2027-01-11')),
    expect: () => [
      const ResultsLoading(),
      ResultsLoaded(
        result: rankDay(votes, candidatesById),
        candidates: candidatesById,
      ),
    ],
  );

  blocTest<ResultsBloc, ResultsState>(
    'a missing file can be retried',
    setUp: () => when(
      () => resultsRepository.getDay('2027-01-11'),
    ).thenThrow(const ContentUnavailable()),
    build: build,
    act: (bloc) => bloc.add(const ResultsRequested('2027-01-11')),
    expect: () => const [ResultsLoading(), ResultsFailure()],
  );

  test('the result and the candidates each tell two loaded states apart', () {
    final loaded = ResultsLoaded(
      result: closedDay,
      candidates: candidatesById,
    );

    expect(
      ResultsLoaded(result: closedDay, candidates: candidatesById),
      loaded,
    );
    expect(
      ResultsLoaded(result: dayWithFirstRound, candidates: candidatesById),
      isNot(loaded),
    );
    expect(
      const ResultsLoaded(result: closedDay, candidates: {}),
      isNot(loaded),
    );
  });
}
