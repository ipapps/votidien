import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/ui/features/candidates/bloc/candidates_bloc.dart';

import '../../../../helpers/fixtures.dart';

void main() {
  late MockCandidateRepository candidateRepository;

  final withdrawn = candidate('zoe', name: 'Zoé Abel', active: false);

  setUp(() {
    candidateRepository = MockCandidateRepository();
    when(
      candidateRepository.getCandidates,
    ).thenAnswer((_) async => [basile, alix, withdrawn, camille]);
  });

  CandidatesBloc build() {
    return CandidatesBloc(candidateRepository: candidateRepository);
  }

  blocTest<CandidatesBloc, CandidatesState>(
    'lists the candidates in the race, by family name',
    build: build,
    act: (bloc) => bloc.add(const CandidatesRequested()),
    expect: () => [
      const CandidatesLoading(),
      CandidatesLoaded([camille, alix, basile]),
    ],
  );

  blocTest<CandidatesBloc, CandidatesState>(
    'a missing list can be retried',
    setUp: () => when(
      candidateRepository.getCandidates,
    ).thenThrow(const ContentUnavailable()),
    build: build,
    act: (bloc) => bloc.add(const CandidatesRequested()),
    expect: () => const [CandidatesLoading(), CandidatesFailure()],
  );

  blocTest<CandidatesBloc, CandidatesState>(
    'a refresh keeps the list in place',
    build: build,
    seed: () => CandidatesLoaded([alix]),
    act: (bloc) => bloc.add(const CandidatesRequested()),
    expect: () => [
      CandidatesLoaded([camille, alix, basile]),
    ],
  );

  blocTest<CandidatesBloc, CandidatesState>(
    'a refresh that fails keeps the list shown',
    setUp: () => when(
      candidateRepository.getCandidates,
    ).thenThrow(const ContentUnavailable()),
    build: build,
    seed: () => CandidatesLoaded([alix]),
    act: (bloc) => bloc.add(const CandidatesRequested()),
    expect: () => <CandidatesState>[],
  );
}
