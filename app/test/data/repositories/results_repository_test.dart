import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/data/models/results_api_model.dart';
import 'package:votidien/data/models/shifts_api_model.dart';
import 'package:votidien/data/repositories/results_repository.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/results.dart';

import '../../helpers/fixtures.dart';

void main() {
  late MockPublicFilesClient client;
  late ResultsRepository repository;

  setUp(() {
    client = MockPublicFilesClient();
    repository = ResultsRepository(filesClient: client);
  });

  test('gives the history', () async {
    when(client.fetchHistory).thenAnswer(
      (_) async => const [DayResultApiModel(closedDay)],
    );

    expect(await repository.getHistory(), [closedDay]);
  });

  test('gives one day', () async {
    const votes = DayVotes(day: '2027-01-11', rounds: []);
    when(
      () => client.fetchDay('2027-01-11'),
    ).thenAnswer((_) async => const DayVotesApiModel(votes));

    expect(await repository.getDay('2027-01-11'), votes);
  });

  test('gives the shifts', () async {
    when(client.fetchShifts).thenAnswer(
      (_) async => const ShiftsApiModel(shiftsOfDay),
    );

    expect(await repository.getShifts(), shiftsOfDay);
  });

  test('every failure is unavailable', () {
    when(client.fetchHistory).thenThrow(Exception('network'));
    when(() => client.fetchDay('d')).thenThrow(Exception('network'));
    when(client.fetchShifts).thenThrow(Exception('network'));

    expect(repository.getHistory(), throwsA(isA<ContentUnavailable>()));
    expect(repository.getDay('d'), throwsA(isA<ContentUnavailable>()));
    expect(repository.getShifts(), throwsA(isA<ContentUnavailable>()));
  });
}
