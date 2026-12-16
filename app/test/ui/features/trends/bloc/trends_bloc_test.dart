import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/domain/use_cases/compute_trends.dart';
import 'package:votidien/ui/features/trends/bloc/trends_bloc.dart';

import '../../../../helpers/fixtures.dart';

void main() {
  late MockResultsRepository resultsRepository;
  late MockCandidateRepository candidateRepository;

  final trends = computeTrends(const [closedDay], shiftsOfDay, candidatesById);

  setUp(() {
    resultsRepository = MockResultsRepository();
    candidateRepository = MockCandidateRepository();
    when(
      resultsRepository.getHistory,
    ).thenAnswer((_) async => const [closedDay]);
    when(resultsRepository.getShifts).thenAnswer((_) async => shiftsOfDay);
    when(
      candidateRepository.getCandidatesById,
    ).thenAnswer((_) async => candidatesById);
  });

  TrendsBloc build() {
    return TrendsBloc(
      resultsRepository: resultsRepository,
      candidateRepository: candidateRepository,
    );
  }

  blocTest<TrendsBloc, TrendsState>(
    'computes the trends from the history and the shifts',
    build: build,
    act: (bloc) => bloc.add(const TrendsRequested()),
    expect: () => [
      const TrendsLoading(),
      TrendsLoaded(trends: trends, candidates: candidatesById),
    ],
  );

  blocTest<TrendsBloc, TrendsState>(
    'a missing history can be retried',
    setUp: () => when(
      resultsRepository.getHistory,
    ).thenThrow(const ContentUnavailable()),
    build: build,
    act: (bloc) => bloc.add(const TrendsRequested()),
    expect: () => const [TrendsLoading(), TrendsFailure()],
  );

  blocTest<TrendsBloc, TrendsState>(
    'missing shifts can be retried',
    setUp: () => when(
      resultsRepository.getShifts,
    ).thenThrow(const ContentUnavailable()),
    build: build,
    act: (bloc) => bloc.add(const TrendsRequested()),
    expect: () => const [TrendsLoading(), TrendsFailure()],
  );

  blocTest<TrendsBloc, TrendsState>(
    'a refresh keeps the screen in place, and the measure picked',
    build: build,
    seed: () => TrendsLoaded(
      trends: trends,
      candidates: candidatesById,
      measure: FlowMeasure.loyalty,
    ),
    act: (bloc) => bloc.add(const TrendsRequested()),
    expect: () => <TrendsState>[],
    verify: (bloc) {
      verify(resultsRepository.getHistory).called(1);
      expect(
        bloc.state,
        isA<TrendsLoaded>().having(
          (state) => state.measure,
          'measure',
          FlowMeasure.loyalty,
        ),
      );
    },
  );

  blocTest<TrendsBloc, TrendsState>(
    'a refresh that fails keeps what was shown',
    setUp: () => when(
      resultsRepository.getHistory,
    ).thenThrow(const ContentUnavailable()),
    build: build,
    seed: () => TrendsLoaded(trends: trends, candidates: candidatesById),
    act: (bloc) => bloc.add(const TrendsRequested()),
    expect: () => <TrendsState>[],
  );

  blocTest<TrendsBloc, TrendsState>(
    'a measure can be chosen',
    build: build,
    seed: () => TrendsLoaded(trends: trends, candidates: candidatesById),
    act: (bloc) => bloc.add(const TrendsMeasureSelected(FlowMeasure.loyalty)),
    expect: () => [
      TrendsLoaded(
        trends: trends,
        candidates: candidatesById,
        measure: FlowMeasure.loyalty,
      ),
    ],
  );

  blocTest<TrendsBloc, TrendsState>(
    'a measure means nothing before the loading',
    build: build,
    act: (bloc) => bloc.add(const TrendsMeasureSelected(FlowMeasure.loyalty)),
    expect: () => const <TrendsState>[],
  );

  test('a measure picked during a refresh stays', () async {
    final bloc = build()..add(const TrendsRequested());
    await pumpEventQueue();
    final reading = Completer<List<DayResult>>();
    when(resultsRepository.getHistory).thenAnswer((_) => reading.future);

    bloc
      ..add(const TrendsRequested())
      ..add(const TrendsMeasureSelected(FlowMeasure.loyalty));
    await pumpEventQueue();
    reading.complete(const [closedDay]);
    await pumpEventQueue();

    expect((bloc.state as TrendsLoaded).measure, FlowMeasure.loyalty);
    await bloc.close();
  });
}
