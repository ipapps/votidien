import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/use_cases/compute_candidate_record.dart';
import 'package:votidien/ui/features/candidates/bloc/candidate_bloc.dart';

import '../../../../helpers/fixtures.dart';

void main() {
  late MockResultsRepository resultsRepository;
  late MockCandidateRepository candidateRepository;

  final record = computeCandidateRecord(
    'alix',
    const [closedDay],
    shiftsOfDay,
    candidatesById,
  );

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

  CandidateBloc build([String id = 'alix']) {
    return CandidateBloc(
      candidateId: id,
      resultsRepository: resultsRepository,
      candidateRepository: candidateRepository,
    );
  }

  blocTest<CandidateBloc, CandidateState>(
    'shows the candidate and what the published files say of them',
    build: build,
    act: (bloc) => bloc.add(const CandidateRequested()),
    expect: () => [
      const CandidateLoading(),
      CandidateLoaded(
        candidate: alix,
        record: record,
        candidates: candidatesById,
      ),
    ],
  );

  blocTest<CandidateBloc, CandidateState>(
    'an unknown candidate is said to be missing, without reading the results',
    build: () => build('nobody'),
    act: (bloc) => bloc.add(const CandidateRequested()),
    expect: () => const [CandidateLoading(), CandidateMissing()],
    verify: (_) => verifyNever(resultsRepository.getHistory),
  );

  blocTest<CandidateBloc, CandidateState>(
    'missing shifts can be retried',
    setUp: () => when(
      resultsRepository.getShifts,
    ).thenThrow(const ContentUnavailable()),
    build: build,
    act: (bloc) => bloc.add(const CandidateRequested()),
    expect: () => const [CandidateLoading(), CandidateFailure()],
  );

  blocTest<CandidateBloc, CandidateState>(
    'a refresh that fails keeps the sheet shown',
    setUp: () => when(
      resultsRepository.getHistory,
    ).thenThrow(const ContentUnavailable()),
    build: build,
    seed: () => CandidateLoaded(
      candidate: alix,
      record: record,
      candidates: candidatesById,
    ),
    act: (bloc) => bloc.add(const CandidateRequested()),
    expect: () => <CandidateState>[],
  );

  test('each field tells two loaded sheets apart', () {
    CandidateLoaded build({
      Candidate? candidate,
      String recordOf = 'alix',
      Map<String, Candidate>? candidates,
    }) {
      return CandidateLoaded(
        candidate: candidate ?? alix,
        record: computeCandidateRecord(
          recordOf,
          const [closedDay],
          shiftsOfDay,
          candidatesById,
        ),
        candidates: candidates ?? candidatesById,
      );
    }

    expect(build(), build());
    expect(build(candidate: basile), isNot(build()));
    expect(build(recordOf: 'basile'), isNot(build()));
    expect(build(candidates: const {}), isNot(build()));
  });
}
