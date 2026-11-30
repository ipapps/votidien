import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/data/models/candidate_api_model.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/candidate.dart';

import '../../helpers/fixtures.dart';

const _model = CandidateApiModel(
  id: 'alix',
  name: 'Alix Moreau',
  sex: Sex.male,
  birthDate: '1961-02-11',
  party: 'Mouvement Alpha',
  partyLogo: 'photos/b.png',
  photo: 'photos/a.png',
  programUrl: 'https://example.org/alix',
  active: true,
);

void main() {
  late MockPublicFilesClient client;
  late CandidateRepository repository;

  setUp(() {
    client = MockPublicFilesClient();
    repository = CandidateRepository(filesClient: client);
    when(() => client.filesUrl).thenReturn(Uri.parse('https://cdn.test/v1/'));
  });

  test('maps the candidates and keeps their photo address', () async {
    when(client.fetchCandidates).thenAnswer((_) async => const [_model]);

    final [candidate] = await repository.getCandidates();

    expect(candidate.id, 'alix');
    expect(candidate.photoUrl, Uri.parse('https://cdn.test/v1/photos/a.png'));
    expect(candidate.logoUrl, Uri.parse('https://cdn.test/v1/photos/b.png'));
  });

  test('reads the file once as long as the app is open', () async {
    when(client.fetchCandidates).thenAnswer((_) async => const [_model]);

    await repository.getCandidates();
    await repository.getCandidates();

    verify(client.fetchCandidates).called(1);
  });

  test('finds a candidate by identifier', () async {
    when(client.fetchCandidates).thenAnswer((_) async => const [_model]);

    final candidates = await repository.getCandidatesById();

    expect(candidates['alix']?.name, 'Alix Moreau');
  });

  test('a failure is unavailable, and the next call tries again', () async {
    when(client.fetchCandidates).thenThrow(Exception('network'));

    await expectLater(
      repository.getCandidates(),
      throwsA(isA<ContentUnavailable>()),
    );
    await expectLater(
      repository.getCandidates(),
      throwsA(isA<ContentUnavailable>()),
    );

    verify(client.fetchCandidates).called(2);
  });
}
