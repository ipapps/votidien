import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/data/models/today_api_model.dart';
import 'package:votidien/data/repositories/vote_repository.dart';
import 'package:votidien/data/services/vote_api_client.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/ballot_choice.dart';
import 'package:votidien/domain/models/today.dart';

import '../../helpers/fixtures.dart';

void main() {
  late MockSessionRepository session;
  late MockVoteApiClient client;
  late MockSecureStore store;
  late VoteRepository repository;

  const myDay = MyDay(votedRound1: true, votedRound2: false, renewing: false);

  Future<void> sendVote() {
    return repository.vote(
      day: '2027-01-12',
      round: 1,
      choice: const CandidateChoice('alix'),
      renew: true,
    );
  }

  void voteAnswers(int status) {
    when(
      () => client.vote(
        token: 'session',
        round: 1,
        candidateId: 'alix',
        renew: any(named: 'renew'),
      ),
    ).thenThrow(VoteApiException(status));
  }

  setUp(() {
    session = MockSessionRepository();
    client = MockVoteApiClient();
    store = MockSecureStore();
    repository = VoteRepository(
      session: session,
      apiClient: client,
      store: store,
    );
    when(session.readToken).thenAnswer((_) async => 'session');
    when(session.clearSession).thenAnswer((_) async {});
    when(() => store.write(any(), any())).thenAnswer((_) async {});
    when(() => store.delete(any())).thenAnswer((_) async {});
  });

  group('my day', () {
    test('is unknown without a session', () async {
      when(session.readToken).thenAnswer((_) async => null);

      expect(await repository.getMyDay(), isNull);
      verifyNever(() => client.fetchMyDay(any()));
    });

    test('comes from the server', () async {
      when(() => client.fetchMyDay('session'))
          .thenAnswer((_) async => const MyDayApiModel(myDay));

      expect(await repository.getMyDay(), myDay);
    });

    test('an expired session is forgotten', () async {
      when(() => client.fetchMyDay('session'))
          .thenThrow(const VoteApiException(401));

      expect(await repository.getMyDay(), isNull);
      verify(session.clearSession).called(1);
    });

    test('another failure keeps the session', () async {
      when(() => client.fetchMyDay('session'))
          .thenThrow(const VoteApiException(500));

      await expectLater(repository.getMyDay(), throwsA(isA<VoteUnavailable>()));
      verifyNever(session.clearSession);
    });
  });

  group('vote', () {
    test('a blank vote sends no candidate and is kept as blank', () async {
      when(
        () => client.vote(
          token: 'session',
          round: 1,
          candidateId: null,
          renew: false,
        ),
      ).thenAnswer((_) async {});

      await repository.vote(
        day: '2027-01-12',
        round: 1,
        choice: const BlankChoice(),
        renew: false,
      );

      final value = verify(
        () => store.write('choice_round_1', captureAny()),
      ).captured.single;
      expect(jsonDecode(value as String), {'day': '2027-01-12', 'blank': true});
    });

    test('keeps the choice of the round on the phone', () async {
      when(
        () => client.vote(
          token: 'session',
          round: 1,
          candidateId: 'alix',
          renew: true,
        ),
      ).thenAnswer((_) async {});

      await sendVote();

      final [key, value] = verify(() => store.write(captureAny(), captureAny()))
          .captured;
      expect(key, 'choice_round_1');
      expect(jsonDecode(value as String), {
        'day': '2027-01-12',
        'candidate': 'alix',
      });
    });

    test('a phone that cannot keep the choice still counts the vote', () async {
      when(
        () => client.vote(
          token: 'session',
          round: 1,
          candidateId: 'alix',
          renew: true,
        ),
      ).thenAnswer((_) async {});
      when(
        () => store.write('choice_round_1', any()),
      ).thenThrow(PlatformException(code: 'keychain'));

      await expectLater(sendVote(), completes);
      verify(() => store.delete('renewal_refused')).called(1);
    });

    test('needs a session', () {
      when(session.readToken).thenAnswer((_) async => null);

      expect(sendVote(), throwsA(isA<SessionRequired>()));
    });

    test('an expired session asks to sign in again', () async {
      voteAnswers(401);

      await expectLater(sendVote(), throwsA(isA<SessionRequired>()));
      verify(session.clearSession).called(1);
    });

    test('each refusal keeps its reason', () async {
      const reasons = {
        409: VoteRefusal.alreadyVoted,
        403: VoteRefusal.roundClosed,
        400: VoteRefusal.notAllowed,
      };
      for (final MapEntry(key: status, value: reason) in reasons.entries) {
        voteAnswers(status);

        await expectLater(
          sendVote(),
          throwsA(isA<VoteRefused>().having((e) => e.reason, 'reason', reason)),
        );
      }
    });

    test('a server error is unavailable and keeps no choice', () async {
      voteAnswers(500);

      await expectLater(sendVote(), throwsA(isA<VoteUnavailable>()));
      verifyNever(() => store.write(any(), any()));
    });

    test('a network failure is unavailable', () {
      when(
        () => client.vote(
          token: 'session',
          round: 1,
          candidateId: 'alix',
          renew: true,
        ),
      ).thenThrow(Exception('network'));

      expect(sendVote(), throwsA(isA<VoteUnavailable>()));
    });
  });

  group('the remembered choice', () {
    void stored(String? value) {
      when(() => store.read('choice_round_2')).thenAnswer((_) async => value);
    }

    Future<BallotChoice?> read() {
      return repository.getChoice(day: '2027-01-12', round: 2);
    }

    test('is empty at first', () async {
      stored(null);

      expect(await read(), isNull);
    });

    test('is given back on the same day', () async {
      stored('{"day":"2027-01-12","candidate":"alix"}');

      expect(await read(), const CandidateChoice('alix'));
    });

    test('a blank vote is given back as blank', () async {
      stored('{"day":"2027-01-12","blank":true}');

      expect(await read(), const BlankChoice());
    });

    test('a blank vote of another day is ignored', () async {
      stored('{"day":"2027-01-11","blank":true}');

      expect(await read(), isNull);
    });

    test('is ignored the next day', () async {
      stored('{"day":"2027-01-11","candidate":"alix"}');

      expect(await read(), isNull);
    });

    test('ignores anything else', () async {
      stored('{"day":3}');

      expect(await read(), isNull);
    });
  });

  group('the last choice', () {
    void stored(String? value) {
      when(() => store.read('choice_round_1')).thenAnswer((_) async => value);
    }

    Future<BallotChoice?> read() => repository.getLastChoice(round: 1);

    test('is empty at first', () async {
      stored(null);

      expect(await read(), isNull);
    });

    test('is given back whatever its day', () async {
      stored('{"day":"2027-01-03","candidate":"alix"}');

      expect(await read(), const CandidateChoice('alix'));
    });

    test('a blank vote is given back as blank', () async {
      stored('{"day":"2027-01-03","blank":true}');

      expect(await read(), const BlankChoice());
    });

    test('ignores anything else', () async {
      stored('{"day":3}');

      expect(await read(), isNull);
    });

    test('a damaged value is not offered', () async {
      stored('{"day":');

      expect(await read(), isNull);
    });

    test('a store that cannot be read offers nothing', () async {
      when(() => store.read('choice_round_1'))
          .thenThrow(const FormatException('locked'));

      expect(await read(), isNull);
    });
  });

  group('the switch of the renewal', () {
    void serverAccepts() {
      when(
        () => client.vote(
          token: 'session',
          round: any(named: 'round'),
          candidateId: 'alix',
          renew: any(named: 'renew'),
        ),
      ).thenAnswer((_) async {});
    }

    Future<void> vote({required bool? renew, int round = 1}) {
      return repository.vote(
        day: '2027-01-12',
        round: round,
        choice: const CandidateChoice('alix'),
        renew: renew,
      );
    }

    test('starts on', () async {
      when(() => store.read('renewal_refused')).thenAnswer((_) async => null);

      expect(await repository.wantsRenewal(), isTrue);
    });

    test('starts off after a refusal', () async {
      when(() => store.read('renewal_refused')).thenAnswer((_) async => 'true');

      expect(await repository.wantsRenewal(), isFalse);
    });

    test('starts off when the phone cannot read it', () async {
      when(() => store.read('renewal_refused')).thenThrow(Exception('locked'));

      expect(await repository.wantsRenewal(), isFalse);
    });

    test('a vote without renewal is remembered as a refusal', () async {
      serverAccepts();

      await vote(renew: false);

      verify(() => store.write('renewal_refused', 'true')).called(1);
    });

    test('a vote with renewal forgets the refusal', () async {
      serverAccepts();

      await vote(renew: true);

      verify(() => store.delete('renewal_refused')).called(1);
      verifyNever(() => store.write('renewal_refused', any()));
    });

    test('a ballot without the switch leaves it as it was', () async {
      serverAccepts();

      await vote(renew: null, round: 2);

      verify(
        () => client.vote(
          token: 'session',
          round: 2,
          candidateId: 'alix',
          renew: null,
        ),
      ).called(1);
      verifyNever(() => store.write('renewal_refused', any()));
      verifyNever(() => store.delete('renewal_refused'));
    });

    test('a refusal stays even if the answer of the server is lost', () async {
      voteAnswers(500);

      await expectLater(
        vote(renew: false),
        throwsA(isA<VoteUnavailable>()),
      );

      verify(() => store.write('renewal_refused', 'true')).called(1);
    });

    test('a failed vote with renewal keeps the earlier refusal', () async {
      voteAnswers(500);

      await expectLater(vote(renew: true), throwsA(isA<VoteUnavailable>()));

      verifyNever(() => store.delete('renewal_refused'));
    });

    test('a phone that cannot write it still votes', () async {
      serverAccepts();
      when(
        () => store.write('renewal_refused', any()),
      ).thenThrow(Exception('locked'));

      await expectLater(vote(renew: false), completes);
    });
  });

  group('stopping the renewal', () {
    test('calls the server', () async {
      when(() => client.stopRenewal('session')).thenAnswer((_) async {});

      await repository.stopRenewal();

      verify(() => client.stopRenewal('session')).called(1);
      verify(() => store.write('renewal_refused', 'true')).called(1);
    });

    test('needs a session', () {
      when(session.readToken).thenAnswer((_) async => null);

      expect(repository.stopRenewal(), throwsA(isA<SessionRequired>()));
    });

    test('a failure is unavailable', () {
      when(() => client.stopRenewal('session'))
          .thenThrow(const VoteApiException(500));

      expect(repository.stopRenewal(), throwsA(isA<VoteUnavailable>()));
    });
  });

  group('forgetting', () {
    test('erases the server, then everything on the phone', () async {
      when(() => client.forgetMe('session')).thenAnswer((_) async {});

      await repository.forgetMe();

      verifyInOrder([
        () => client.forgetMe('session'),
        () => store.delete('choice_round_1'),
        () => store.delete('choice_round_2'),
        () => store.delete('renewal_refused'),
        session.clearSession,
      ]);
    });

    test('a phone that cannot erase keeps the session to try again', () async {
      when(() => client.forgetMe('session')).thenAnswer((_) async {});
      when(
        () => store.delete('choice_round_2'),
      ).thenThrow(PlatformException(code: 'keychain'));

      await expectLater(repository.forgetMe(), throwsA(isA<VoteUnavailable>()));
      verifyNever(session.clearSession);
    });

    test('needs a session', () {
      when(session.readToken).thenAnswer((_) async => null);

      expect(repository.forgetMe(), throwsA(isA<SessionRequired>()));
    });

    test('a failure keeps everything on the phone', () async {
      when(() => client.forgetMe('session'))
          .thenThrow(const VoteApiException(500));

      await expectLater(repository.forgetMe(), throwsA(isA<VoteUnavailable>()));
      verifyNever(session.clearSession);
      verifyNever(() => store.delete(any()));
    });
  });
}
