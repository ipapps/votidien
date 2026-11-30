import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/data/models/today_api_model.dart';
import 'package:votidien/data/repositories/today_repository.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/today.dart';

import '../../helpers/fixtures.dart';

void main() {
  late MockPublicFilesClient client;
  late TodayRepository repository;

  setUp(() {
    client = MockPublicFilesClient();
    repository = TodayRepository(filesClient: client);
  });

  test('gives today', () async {
    final expected = today();
    when(client.fetchToday).thenAnswer((_) async => TodayApiModel(expected));

    expect(await repository.getToday(), expected);
  });

  test('a contract too new asks for an update', () {
    when(client.fetchToday).thenThrow(const UpdateRequired());

    expect(repository.getToday(), throwsA(isA<UpdateRequired>()));
  });

  test('an unreachable file is unavailable, never the end', () {
    when(client.fetchToday).thenThrow(Exception('network'));

    expect(repository.getToday(), throwsA(isA<ContentUnavailable>()));
  });

  test('gives the participation', () async {
    const live = Live(round: 1, voters: 3);
    when(client.fetchLive).thenAnswer((_) async => const LiveApiModel(live));

    expect(await repository.getLive(), live);
  });

  test('a missing participation is unavailable', () {
    when(client.fetchLive).thenThrow(Exception('network'));

    expect(repository.getLive(), throwsA(isA<ContentUnavailable>()));
  });
}
