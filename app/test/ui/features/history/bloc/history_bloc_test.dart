import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/ui/features/history/bloc/history_bloc.dart';

import '../../../../helpers/fixtures.dart';

void main() {
  late MockResultsRepository resultsRepository;
  late MockCandidateRepository candidateRepository;

  setUp(() {
    resultsRepository = MockResultsRepository();
    candidateRepository = MockCandidateRepository();
    when(
      candidateRepository.getCandidatesById,
    ).thenAnswer((_) async => candidatesById);
  });

  HistoryBloc build() {
    return HistoryBloc(
      resultsRepository: resultsRepository,
      candidateRepository: candidateRepository,
    );
  }

  blocTest<HistoryBloc, HistoryState>(
    'loads the closed days',
    setUp: () => when(
      resultsRepository.getHistory,
    ).thenAnswer((_) async => const [closedDay]),
    build: build,
    act: (bloc) => bloc.add(const HistoryRequested()),
    expect: () => [
      const HistoryLoading(),
      HistoryLoaded(days: const [closedDay], candidates: candidatesById),
    ],
  );

  blocTest<HistoryBloc, HistoryState>(
    'a missing file can be retried',
    setUp: () => when(
      resultsRepository.getHistory,
    ).thenThrow(const ContentUnavailable()),
    build: build,
    act: (bloc) => bloc.add(const HistoryRequested()),
    expect: () => const [HistoryLoading(), HistoryFailure()],
  );

  test('the days and the candidates each tell two loaded states apart', () {
    final loaded = HistoryLoaded(
      days: const [closedDay],
      candidates: candidatesById,
    );

    expect(
      HistoryLoaded(days: const [closedDay], candidates: candidatesById),
      loaded,
    );
    expect(
      HistoryLoaded(days: const [], candidates: candidatesById),
      isNot(loaded),
    );
    expect(
      const HistoryLoaded(days: [closedDay], candidates: {}),
      isNot(loaded),
    );
  });
}
