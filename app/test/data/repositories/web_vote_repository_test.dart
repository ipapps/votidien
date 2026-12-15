import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/data/models/today_api_model.dart';
import 'package:votidien/data/repositories/web_session_repository.dart';
import 'package:votidien/data/repositories/web_vote_repository.dart';
import 'package:votidien/data/services/vote_api_client.dart';
import 'package:votidien/data/services/web_sign_in_service.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/ballot_choice.dart';
import 'package:votidien/domain/models/today.dart';

import '../../helpers/fixtures.dart';

class MockWebSignInService extends Mock implements WebSignInService {}

void main() {
  late MockVoteApiClient client;
  late WebSessionRepository session;
  late WebVoteRepository repository;

  const day = '2027-01-12';
  const myDay = MyDay(votedRound1: true, votedRound2: false, renewing: false);
  const alix = CandidateChoice('alix');
  const webClosed = VoteApiException(403, code: 'web_closed');

  setUp(() {
    client = MockVoteApiClient();
    session = WebSessionRepository(
      service: MockWebSignInService(),
      apiClient: client,
      googleClientId: 'google-client',
      turnstileSiteKey: 'site-key',
    );
    repository = WebVoteRepository(session: session, apiClient: client);
  });

  void dayAnswers(Object answer) {
    final call = when(() => client.fetchMyDay(null));
    if (answer is MyDayApiModel) {
      call.thenAnswer((_) async => answer);
    } else {
      call.thenThrow(answer);
    }
  }

  void voteAnswers([Object? refusal]) {
    final call = when(
      () => client.vote(
        token: null,
        round: 1,
        candidateId: any(named: 'candidateId'),
        renew: false,
      ),
    );
    if (refusal == null) {
      call.thenAnswer((_) async {});
    } else {
      call.thenThrow(refusal);
    }
  }

  Future<void> vote([BallotChoice choice = alix]) =>
      repository.vote(day: day, round: 1, choice: choice, renew: false);

  group('my day', () {
    test('asks the server, which alone can read the cookie', () async {
      dayAnswers(const MyDayApiModel(myDay));

      expect(await repository.getMyDay(), myDay);
    });

    test('is null without a session', () async {
      dayAnswers(const VoteApiException(401, code: 'unauthorized'));

      expect(await repository.getMyDay(), isNull);

      expect(session.mayBeOpen, isFalse);
    });

    test('learns without a session that the website closed', () async {
      dayAnswers(const VoteApiException(401, code: 'unauthorized'));
      await repository.getMyDay();

      dayAnswers(webClosed);

      await expectLater(repository.getMyDay(), throwsA(isA<WebVoteClosed>()));
    });

    test('finds the session that another tab opened', () async {
      dayAnswers(const VoteApiException(401, code: 'unauthorized'));
      await repository.getMyDay();

      dayAnswers(const MyDayApiModel(myDay));

      expect(await repository.getMyDay(), myDay);
      expect(session.mayBeOpen, isTrue);
    });

    test('says that the website is closed', () {
      dayAnswers(webClosed);

      expect(repository.getMyDay(), throwsA(isA<WebVoteClosed>()));
    });

    test('is not available without the server', () async {
      for (final failure in [
        const VoteApiException(500),
        Exception('network'),
      ]) {
        dayAnswers(failure);

        await expectLater(
          repository.getMyDay(),
          throwsA(isA<VoteUnavailable>()),
        );
      }
      expect(session.mayBeOpen, isTrue);
    });
  });

  group('the vote', () {
    test('goes to the server, then is remembered for the page', () async {
      voteAnswers();

      await vote();

      verify(
        () => client.vote(
          token: null,
          round: 1,
          candidateId: 'alix',
          renew: false,
        ),
      ).called(1);
      expect(await repository.getChoice(day: day, round: 1), alix);
      expect(await repository.getLastChoice(round: 1), alix);
      expect(await repository.getChoice(day: '2027-01-13', round: 1), isNull);
      expect(await repository.getChoice(day: day, round: 2), isNull);
      expect(await repository.getLastChoice(round: 2), isNull);
    });

    test('can be blank', () async {
      voteAnswers();

      await vote(const BlankChoice());

      verify(
        () => client.vote(
          token: null,
          round: 1,
          candidateId: null,
          renew: false,
        ),
      ).called(1);
      expect(
        await repository.getChoice(day: day, round: 1),
        const BlankChoice(),
      );
    });

    test('asks to sign in without a session', () async {
      voteAnswers(const VoteApiException(401, code: 'unauthorized'));

      await expectLater(vote(), throwsA(isA<SessionRequired>()));
      await expectLater(vote(), throwsA(isA<SessionRequired>()));

      verify(
        () => client.vote(
          token: null,
          round: 1,
          candidateId: 'alix',
          renew: false,
        ),
      ).called(1);
    });

    test('is forgotten with the session, for who signs in next', () async {
      voteAnswers();
      await vote();

      dayAnswers(const VoteApiException(401, code: 'unauthorized'));
      await repository.getMyDay();

      expect(await repository.getChoice(day: day, round: 1), isNull);
      expect(await repository.getLastChoice(round: 1), isNull);
    });

    test('tells a closed website from a closed round', () async {
      voteAnswers(webClosed);
      await expectLater(vote(), throwsA(isA<WebVoteClosed>()));

      voteAnswers(const VoteApiException(403, code: 'round_closed'));
      await expectLater(
        vote(),
        throwsA(
          isA<VoteRefused>().having(
            (refused) => refused.reason,
            'reason',
            VoteRefusal.roundClosed,
          ),
        ),
      );
    });

    test('a vote that failed is not remembered', () async {
      for (final failure in [
        const VoteApiException(500),
        Exception('network'),
      ]) {
        voteAnswers(failure);

        await expectLater(vote(), throwsA(isA<VoteUnavailable>()));
      }
      expect(await repository.getLastChoice(round: 1), isNull);
    });

    test('the ballot of the website never starts renewing', () async {
      expect(await repository.wantsRenewal(), isFalse);
    });
  });
}
