import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:votidien/data/services/public_files_client.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/reminder.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/domain/models/today.dart';

final _deviceNow = DateTime.utc(2027, 1, 12, 9);

PublicFilesClient _clientFor(
  String path,
  String body, {
  Map<String, String> headers = const {},
  int status = 200,
}) {
  return PublicFilesClient(
    baseUrl: Uri.parse('https://cdn.test'),
    now: () => _deviceNow,
    httpClient: MockClient((request) async {
      expect(request.url, Uri.parse('https://cdn.test/v1/$path'));
      return http.Response.bytes(
        utf8.encode(body),
        status,
        headers: headers,
      );
    }),
  );
}

const Map<String, Object?> _candidate = {
  'id': 'elise',
  'name': 'Élise Fontaine',
  'sex': 'F',
  'birth_date': '1959-07-17',
  'party': 'Alliance',
  'party_logo': 'photos/def.png',
  'photo': 'photos/abc.png',
  'program_url': 'https://example.org/elise',
  'active': true,
};

const Map<String, Object?> _today = {
  'contract': 1,
  'day': '2027-01-12',
  'status': 'actif',
  'duel_only': false,
  'hours': {
    'opens': '08:00',
    'first_closes': '18:00',
    'second_closes': '20:00',
  },
  'open_round': {
    'round': 2,
    'closes_at': '20:00',
    'closes_at_utc': '2027-01-12T19:00:00Z',
  },
  'duel': {'first': 'a', 'second': 'b'},
  'last_closure': {'day': '2027-01-12', 'round': 1},
  'reminders': [
    {'at': '2027-01-13T07:00:00Z', 'kind': 'vote_opens'},
    {'at': '2027-01-13T17:00:00Z', 'kind': 'first_results'},
    {'at': '2027-04-20T06:00:00Z', 'kind': 'duel_opens'},
    {'at': '2027-01-13T19:00:00Z', 'kind': 'day_results'},
  ],
};

void main() {
  test('reads the candidates with their accents', () async {
    final client = _clientFor(
      'candidates.json',
      jsonEncode({
        'candidates': [_candidate],
      }),
    );

    final [model] = await client.fetchCandidates();
    final candidate = model.toDomain(client.filesUrl);

    expect(candidate.name, 'Élise Fontaine');
    expect(candidate.title, 'Présidente');
    expect(candidate.birthDate, DateTime(1959, 7, 17));
    expect(candidate.party, 'Alliance');
    expect(candidate.logoUrl, Uri.parse('https://cdn.test/v1/photos/def.png'));
    expect(
      candidate.photoUrl,
      Uri.parse('https://cdn.test/v1/photos/abc.png'),
    );
    expect(candidate.programUrl, Uri.parse('https://example.org/elise'));
    expect(candidate.active, isTrue);
  });

  test('a candidate without a photo is refused', () {
    final client = _clientFor(
      'candidates.json',
      jsonEncode({
        'candidates': [
          {..._candidate, 'photo': null},
        ],
      }),
    );

    expect(client.fetchCandidates(), throwsA(isA<Exception>()));
  });

  test('a candidate without a logo has no address', () async {
    final client = _clientFor(
      'candidates.json',
      jsonEncode({
        'candidates': [
          {..._candidate, 'party_logo': null},
        ],
      }),
    );

    final [model] = await client.fetchCandidates();

    expect(model.toDomain(client.filesUrl).logoUrl, isNull);
  });

  test('a broken candidate is refused', () {
    final client = _clientFor(
      'candidates.json',
      jsonEncode({
        'candidates': [
          {..._candidate, 'sex': 'X'},
        ],
      }),
    );

    expect(client.fetchCandidates(), throwsFormatException);
  });

  test('reads today with the time of the server', () async {
    final client = _clientFor(
      'today.json',
      jsonEncode(_today),
      headers: {'date': 'Tue, 12 Jan 2027 10:00:00 GMT'},
    );

    final today = (await client.fetchToday()).today;

    expect(today.day, '2027-01-12');
    expect(today.status, AppStatus.active);
    expect(today.duelOnly, isFalse);
    expect(today.hours.opens, '08:00');
    expect(today.hours.firstCloses, '18:00');
    expect(today.hours.secondCloses, '20:00');
    expect(today.openRound?.round, 2);
    expect(today.openRound?.closesAt, '20:00');
    expect(today.openRound?.closesAtInstant, DateTime.utc(2027, 1, 12, 19));
    expect(today.duel, const Duel(first: 'a', second: 'b'));
    expect(today.lastClosure, const Closure(day: '2027-01-12', round: 1));
    expect(today.serverTime, DateTime.utc(2027, 1, 12, 10));
  });

  test('reads the reminders of the week', () async {
    final client = _clientFor('today.json', jsonEncode(_today));

    final reminders = (await client.fetchToday()).today.reminders;

    expect(
      reminders.first,
      Reminder(
        at: DateTime.utc(2027, 1, 13, 7),
        kind: ReminderKind.voteOpens,
      ),
    );
    expect(reminders.map((reminder) => reminder.kind), [
      ReminderKind.voteOpens,
      ReminderKind.firstResults,
      ReminderKind.duelOpens,
      ReminderKind.dayResults,
    ]);
  });

  test('a reminder of a later version is skipped', () async {
    final client = _clientFor(
      'today.json',
      jsonEncode({
        ..._today,
        'reminders': [
          {'at': '2027-01-13T07:00:00Z', 'kind': 'autre'},
          {'at': '2027-01-13T17:00:00Z', 'kind': 'first_results'},
        ],
      }),
    );

    final reminders = (await client.fetchToday()).today.reminders;

    expect(reminders.single.kind, ReminderKind.firstResults);
  });

  test('without a date header, the phone gives the time', () async {
    final client = _clientFor('today.json', jsonEncode(_today));

    expect((await client.fetchToday()).today.serverTime, _deviceNow);
  });

  test('reads a day without round, duel or closure', () async {
    final client = _clientFor(
      'today.json',
      jsonEncode({
        ..._today,
        'open_round': null,
        'duel': null,
        'last_closure': null,
      }),
    );

    final today = (await client.fetchToday()).today;

    expect(today.openRound, isNull);
    expect(today.duel, isNull);
    expect(today.lastClosure, isNull);
  });

  test('a time skipped by the clock change has no instant', () async {
    final client = _clientFor(
      'today.json',
      jsonEncode({
        ..._today,
        'open_round': {
          'round': 1,
          'closes_at': '02:30',
          'closes_at_utc': null,
        },
      }),
    );

    final today = (await client.fetchToday()).today;

    expect(today.openRound?.closesAtInstant, isNull);
  });

  test('each status has its name', () async {
    const statuses = {
      'actif': AppStatus.active,
      'silence': AppStatus.silence,
      'pause': AppStatus.paused,
      'termine': AppStatus.finished,
    };
    for (final MapEntry(key: name, value: status) in statuses.entries) {
      final client = _clientFor(
        'today.json',
        jsonEncode({..._today, 'status': name}),
      );

      expect((await client.fetchToday()).today.status, status);
    }
  });

  test('a newer contract asks for an update, whatever follows', () {
    final client = _clientFor('today.json', jsonEncode({'contract': 2}));

    expect(client.fetchToday(), throwsA(isA<UpdateRequired>()));
  });

  test('the current contract is accepted', () async {
    final client = _clientFor('today.json', jsonEncode(_today));

    expect((await client.fetchToday()).today.day, '2027-01-12');
  });

  test('broken parts of today are refused', () {
    const broken = <Map<String, Object?>>[
      {'day': 3},
      {'status': 'autre'},
      {
        'open_round': {'round': 'un'},
      },
      {
        'duel': {'first': 1},
      },
      {
        'last_closure': {'day': 1},
      },
      {
        'reminders': [
          {'at': 1},
        ],
      },
    ];
    for (final part in broken) {
      final client = _clientFor(
        'today.json',
        jsonEncode({..._today, ...part}),
      );

      expect(client.fetchToday(), throwsFormatException, reason: '$part');
    }
  });

  test('reads the participation, and refuses a broken one', () async {
    final client = _clientFor(
      'live.json',
      jsonEncode({'day': '2027-01-12', 'round': 1, 'voters': 42}),
    );

    final live = (await client.fetchLive()).live;

    expect(live.round, 1);
    expect(live.voters, 42);
    expect(
      _clientFor('live.json', jsonEncode({'round': 1})).fetchLive(),
      throwsFormatException,
    );
  });

  const round = {
    'round': 1,
    'direct_votes': 3,
    'renewed_votes': 1,
    'ranking': [
      {'candidate': 'a', 'votes': 3, 'share_tenths': 750},
    ],
  };
  const day = {
    'day': '2027-01-12',
    'winner': 'a',
    'rounds': [round],
  };

  test('reads the history', () async {
    final client = _clientFor(
      'history.json',
      jsonEncode({
        'days': [day],
      }),
    );

    final [model] = await client.fetchHistory();
    final result = model.result;

    expect(result.day, '2027-01-12');
    expect(result.winnerId, 'a');
    expect(result.roundNumber(1)?.voters, 4);
    expect(result.roundNumber(1)?.ranking.single.candidateId, 'a');
    expect(result.roundNumber(1)?.ranking.single.votes, 3);
    expect(result.roundNumber(1)?.ranking.single.shareTenths, 750);
    expect(result.roundNumber(1)?.blankVotes, 0);
    expect(result.roundNumber(2), isNull);
  });

  test('reads the blank votes of a round', () async {
    final client = _clientFor(
      'history.json',
      jsonEncode({
        'days': [
          {
            ...day,
            'rounds': [
              {...round, 'blank_votes': 2},
            ],
          },
        ],
      }),
    );

    final [model] = await client.fetchHistory();

    expect(model.result.roundNumber(1)?.blankVotes, 2);
  });

  test('broken results are refused', () {
    const broken = <Map<String, Object?>>[
      {'day': 1, 'winner': null, 'rounds': <Object>[]},
      {
        'day': 'd',
        'winner': null,
        'rounds': [
          {'round': 'un'},
        ],
      },
      {
        'day': 'd',
        'winner': null,
        'rounds': [
          {
            'round': 1,
            'direct_votes': 1,
            'renewed_votes': 0,
            'ranking': [
              {'candidate': 1},
            ],
          },
        ],
      },
      {
        'day': 'd',
        'winner': null,
        'rounds': [
          {...round, 'blank_votes': 'deux'},
        ],
      },
    ];
    for (final part in broken) {
      final client = _clientFor(
        'history.json',
        jsonEncode({
          'days': [part],
        }),
      );

      expect(client.fetchHistory(), throwsFormatException, reason: '$part');
    }
  });

  test('reads the votes of a day', () async {
    final client = _clientFor(
      'days/2027-01-12.json',
      jsonEncode({
        'day': '2027-01-12',
        'rounds': [
          {
            'round': 1,
            'votes': {'a': 3, 'b': 1},
          },
          {
            'round': 2,
            'votes': {'a': 2},
            'blank': 1,
          },
        ],
      }),
    );

    final votes = (await client.fetchDay('2027-01-12')).votes;

    expect(
      votes,
      const DayVotes(
        day: '2027-01-12',
        rounds: [
          RoundVotes(round: 1, votes: {'a': 3, 'b': 1}),
          RoundVotes(round: 2, votes: {'a': 2}, blank: 1),
        ],
      ),
    );
  });

  test('a broken day is refused', () {
    const broken = <Map<String, Object?>>[
      {'day': '2027-01-12'},
      {
        'day': '2027-01-12',
        'rounds': [
          {'round': 'un'},
        ],
      },
      {
        'day': '2027-01-12',
        'rounds': [
          {
            'round': 1,
            'votes': {'a': 'trois'},
          },
        ],
      },
    ];

    for (final part in broken) {
      expect(
        _clientFor('days/d.json', jsonEncode(part)).fetchDay('d'),
        throwsFormatException,
        reason: '$part',
      );
    }
  });

  test('reads the shifts', () async {
    const flow = {'from': 'a', 'to': 'b', 'voters': 2, 'share_tenths': 200};
    final client = _clientFor(
      'shifts.json',
      jsonEncode({
        'day': '2027-01-12',
        'daily': [flow],
        'transfers': [flow],
        'loyalty': [
          {'candidate': 'a', 'loyal': 3, 'voters': 4, 'share_tenths': 750},
        ],
      }),
    );

    final shifts = (await client.fetchShifts()).shifts;

    expect(shifts.day, '2027-01-12');
    expect(shifts.daily.single.fromId, 'a');
    expect(shifts.daily.single.toId, 'b');
    expect(shifts.daily.single.voters, 2);
    expect(shifts.daily.single.shareTenths, 200);
    expect(shifts.transfers, hasLength(1));
    expect(shifts.loyalty.single.candidateId, 'a');
    expect(shifts.loyalty.single.loyal, 3);
    expect(shifts.loyalty.single.voters, 4);
    expect(shifts.loyalty.single.shareTenths, 750);
  });

  test('broken shifts are refused', () {
    const valid = {
      'day': null,
      'daily': <Object>[],
      'transfers': <Object>[],
      'loyalty': <Object>[],
    };
    const broken = <Map<String, Object?>>[
      {'daily': 3},
      {
        'daily': [
          {'from': 1},
        ],
      },
      {
        'loyalty': [
          {'candidate': 1},
        ],
      },
    ];
    for (final part in broken) {
      final client = _clientFor(
        'shifts.json',
        jsonEncode({...valid, ...part}),
      );

      expect(client.fetchShifts(), throwsFormatException, reason: '$part');
    }
  });

  test('a silent server is given up on', () {
    final client = PublicFilesClient(
      baseUrl: Uri.parse('https://cdn.test'),
      now: () => _deviceNow,
      timeout: const Duration(milliseconds: 1),
      httpClient: MockClient((_) => Completer<http.Response>().future),
    );

    expect(client.fetchLive(), throwsA(isA<TimeoutException>()));
  });

  test('a silent server is given up on after fifteen seconds', () {
    fakeAsync((time) {
      final client = PublicFilesClient(
        baseUrl: Uri.parse('https://cdn.test'),
        now: () => _deviceNow,
        httpClient: MockClient((_) => Completer<http.Response>().future),
      );
      Object? failure;
      unawaited(
        client.fetchLive().then<void>(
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

  test('an error status is an exception', () {
    final client = _clientFor('today.json', '', status: 404);

    expect(
      client.fetchToday(),
      throwsA(
        isA<PublicFileException>().having((e) => e.statusCode, 'status', 404),
      ),
    );
  });
}
