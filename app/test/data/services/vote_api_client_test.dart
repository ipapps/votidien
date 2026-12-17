import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:votidien/data/services/vote_api_client.dart';

void main() {
  late http.Request sent;

  VoteApiClient clientReturning(http.Response response) {
    return VoteApiClient(
      baseUrl: Uri.parse('https://api.test'),
      httpClient: MockClient((request) async {
        sent = request;
        return response;
      }),
    );
  }

  test('asks for a challenge', () async {
    final client = clientReturning(
      http.Response(jsonEncode({'challenge': 'abc'}), 200),
    );

    expect(await client.fetchChallenge(), 'abc');
    expect(sent.method, 'POST');
    expect(sent.url, Uri.parse('https://api.test/v1/auth/challenge'));
    expect(sent.headers['content-type'], startsWith('application/json'));
    expect(sent.headers.containsKey('authorization'), isFalse);
  });

  test('exchanges an identity token for a session', () async {
    final client = clientReturning(
      http.Response(jsonEncode({'token': 'session'}), 200),
    );

    final token = await client.signIn(
      provider: 'google',
      idToken: 'id',
      challenge: 'abc',
      proof: const {'platform': 'android', 'token': 'proof'},
    );

    expect(token, 'session');
    expect(sent.url, Uri.parse('https://api.test/v1/auth'));
    expect(jsonDecode(sent.body), {
      'provider': 'google',
      'idToken': 'id',
      'challenge': 'abc',
      'proof': {'platform': 'android', 'token': 'proof'},
    });
  });

  test('signs in from the website without reading any session', () async {
    final client = clientReturning(http.Response('', 204));

    await client.signInFromWeb(
      provider: 'apple',
      idToken: 'id',
      challenge: 'abc',
      proof: const {'platform': 'web', 'turnstile': 'ticket'},
    );

    expect(sent.url, Uri.parse('https://api.test/v1/auth'));
    expect(sent.headers.containsKey('authorization'), isFalse);
    expect(jsonDecode(sent.body), {
      'provider': 'apple',
      'idToken': 'id',
      'challenge': 'abc',
      'proof': {'platform': 'web', 'turnstile': 'ticket'},
    });
  });

  // The server only lets the website send a content type.
  test('the website never sends a session of its own', () async {
    final client = clientReturning(
      http.Response(
        jsonEncode({
          'votedRound1': false,
          'votedRound2': false,
          'renewing': false,
          'renewalEndsAt': null,
        }),
        200,
      ),
    );

    await client.fetchMyDay(null);
    expect(sent.headers.containsKey('authorization'), isFalse);

    await client.vote(token: null, round: 1, candidateId: 'a', renew: false);
    expect(sent.headers.keys, ['content-type']);
  });

  test('the name of a refusal tells a closed website from the rest', () async {
    Future<VoteApiException> refusal(String body) async {
      final client = clientReturning(http.Response(body, 403));
      try {
        await client.fetchChallenge();
      } on VoteApiException catch (error) {
        return error;
      }
      throw StateError('The answer was accepted');
    }

    expect((await refusal('{"error":"web_closed"}')).isWebClosed, isTrue);
    expect((await refusal('{"error":"round_closed"}')).isWebClosed, isFalse);
    for (final body in ['', '<html>', '[]', '{"error":403}']) {
      expect((await refusal(body)).code, isNull, reason: body);
    }
  });

  test('no renewal has no end', () async {
    final client = clientReturning(
      http.Response(
        jsonEncode({
          'votedRound1': false,
          'votedRound2': false,
          'renewing': false,
          'renewalEndsAt': null,
        }),
        200,
      ),
    );

    final myDay = (await client.fetchMyDay('session')).myDay;

    expect(myDay.renewalEndsAt, isNull);
  });

  test('reads what the voter has done today', () async {
    final client = clientReturning(
      http.Response(
        jsonEncode({
          'votedRound1': true,
          'votedRound2': false,
          'renewing': true,
          'renewalEndsAt': '2027-01-19T19:00:00Z',
        }),
        200,
      ),
    );

    final myDay = (await client.fetchMyDay('session')).myDay;

    expect(myDay.votedRound1, isTrue);
    expect(myDay.votedRound2, isFalse);
    expect(myDay.renewing, isTrue);
    expect(myDay.renewalEndsAt, DateTime.utc(2027, 1, 19, 19));
    expect(sent.method, 'GET');
    expect(sent.url, Uri.parse('https://api.test/v1/me/today'));
    expect(sent.headers['authorization'], 'Bearer session');
  });

  test('a broken answer about the day is refused', () {
    final client = clientReturning(http.Response('{}', 200));

    expect(client.fetchMyDay('session'), throwsFormatException);
  });

  test('sends a vote', () async {
    final client = clientReturning(http.Response('', 201));

    await client.vote(
      token: 'session',
      round: 2,
      candidateId: 'alix',
      renew: true,
    );

    expect(sent.url, Uri.parse('https://api.test/v1/vote'));
    expect(sent.headers['authorization'], 'Bearer session');
    expect(jsonDecode(sent.body), {
      'round': 2,
      'candidateId': 'alix',
      'renew': true,
    });
  });

  test('sends a blank vote without a candidate', () async {
    final client = clientReturning(http.Response('', 201));

    await client.vote(
      token: 'session',
      round: 1,
      candidateId: null,
      renew: false,
    );

    expect(jsonDecode(sent.body), {
      'round': 1,
      'blank': true,
      'renew': false,
    });
  });

  test('a ballot without the switch sends a null answer', () async {
    final client = clientReturning(http.Response('', 201));

    await client.vote(
      token: 'session',
      round: 2,
      candidateId: 'alix',
      renew: null,
    );

    expect(jsonDecode(sent.body), {
      'round': 2,
      'candidateId': 'alix',
      'renew': null,
    });
  });

  test('stops the renewal', () async {
    final client = clientReturning(http.Response('', 204));

    await client.stopRenewal('session');

    expect(sent.method, 'DELETE');
    expect(sent.url, Uri.parse('https://api.test/v1/me/reconduction'));
    expect(sent.headers['authorization'], 'Bearer session');
  });

  test('erases the voter', () async {
    final client = clientReturning(http.Response('', 204));

    await client.forgetMe('session');

    expect(sent.method, 'DELETE');
    expect(sent.url, Uri.parse('https://api.test/v1/me'));
  });

  test('an answer from 400 up is an exception', () {
    for (final status in [400, 401, 403, 409, 500]) {
      final client = clientReturning(http.Response('{}', status));

      expect(
        client.vote(token: 't', round: 1, candidateId: 'a', renew: false),
        throwsA(
          isA<VoteApiException>().having(
            (e) => e.statusCode,
            'status',
            status,
          ),
        ),
      );
    }
  });

  test('a silent server is given up on, whatever the call', () {
    final client = VoteApiClient(
      baseUrl: Uri.parse('https://api.test'),
      timeout: const Duration(milliseconds: 1),
      httpClient: MockClient((_) => Completer<http.Response>().future),
    );

    expect(client.fetchChallenge(), throwsA(isA<TimeoutException>()));
    expect(client.fetchMyDay('t'), throwsA(isA<TimeoutException>()));
    expect(client.forgetMe('t'), throwsA(isA<TimeoutException>()));
  });

  test('a silent server is given up on after fifteen seconds', () {
    fakeAsync((time) {
      final client = VoteApiClient(
        baseUrl: Uri.parse('https://api.test'),
        httpClient: MockClient((_) => Completer<http.Response>().future),
      );
      Object? failure;
      unawaited(
        client.fetchChallenge().then<void>(
          (_) {},
          onError: (Object error) => failure = error,
        ),
      );

      time.elapse(const Duration(seconds: 14));
      expect(failure, isNull);

      time.elapse(const Duration(seconds: 1));
      expect(failure, isA<TimeoutException>());
    });
  });

  test('an answer below 400 is fine', () async {
    final client = clientReturning(http.Response('', 399));

    await expectLater(client.forgetMe('session'), completes);
  });

  test('an error on a read or a delete is an exception', () {
    final client = clientReturning(http.Response('', 401));

    expect(client.fetchMyDay('t'), throwsA(isA<VoteApiException>()));
    expect(client.stopRenewal('t'), throwsA(isA<VoteApiException>()));
  });

  test('the erasure page sits on the voting server', () {
    final client = clientReturning(http.Response('', 200));

    expect(client.erasurePage, Uri.parse('https://api.test/suppression'));
  });
}
