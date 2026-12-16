import 'dart:async';
import 'dart:math';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/reminder.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/domain/models/today.dart';
import 'package:votidien/ui/features/home/bloc/home_bloc.dart';

import '../../../../helpers/fixtures.dart';

void main() {
  late MockTodayRepository todayRepository;
  late MockResultsRepository resultsRepository;
  late MockCandidateRepository candidateRepository;
  late MockVoteRepository voteRepository;
  late MockReminderRepository reminderRepository;
  late List<HomeBloc> built;
  late DateTime now;

  const live = Live(round: 1, voters: 12);
  const closure = Closure(day: '2027-01-11', round: 2);
  const voted = MyDay(votedRound1: true, votedRound2: false, renewing: false);

  HomeBloc build({Random? random}) {
    final bloc = HomeBloc(
      todayRepository: todayRepository,
      resultsRepository: resultsRepository,
      candidateRepository: candidateRepository,
      voteRepository: voteRepository,
      reminderRepository: reminderRepository,
      now: () => now,
      random: random ?? ZeroRandom(),
    );
    built.add(bloc);
    return bloc;
  }

  void todayIs(Today value) {
    when(todayRepository.getToday).thenAnswer((_) async => value);
  }

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  Future<void> tickAt(DateTime moment) async {
    now = moment;
    for (final bloc in built) {
      if (!bloc.isClosed) bloc.add(const HomeTicked());
    }
    await settle();
    await settle();
  }

  setUp(() {
    todayRepository = MockTodayRepository();
    resultsRepository = MockResultsRepository();
    candidateRepository = MockCandidateRepository();
    voteRepository = MockVoteRepository();
    reminderRepository = MockReminderRepository();
    built = [];
    now = serverNow;
    when(
      candidateRepository.getCandidatesById,
    ).thenAnswer((_) async => candidatesById);
    when(todayRepository.getLive).thenAnswer((_) async => live);
    when(
      resultsRepository.getHistory,
    ).thenAnswer((_) async => const [closedDay]);
    when(voteRepository.getMyDay).thenAnswer((_) async => null);
    when(
      () => reminderRepository.sync(any(), day: any(named: 'day')),
    ).thenAnswer((_) async {});
    when(() => reminderRepository.syncRenewal(any())).thenAnswer((_) async {});
  });

  blocTest<HomeBloc, HomeState>(
    'shows the open round, its participation and the last results',
    setUp: () => todayIs(today(open: openRound(), lastClosure: closure)),
    build: build,
    act: (bloc) => bloc.add(const HomeRefreshed()),
    expect: () => [
      const HomeLoading(),
      HomeLoaded(
        today: today(open: openRound(), lastClosure: closure),
        deadline: DateTime.utc(2027, 1, 12, 17),
        live: live,
        latest: closedDay,
        candidates: candidatesById,
        myDay: null,
        history: const [closedDay],
        myDayRead: true,
        nextRefresh: serverNow.add(const Duration(seconds: 30)),
      ),
    ],
  );

  blocTest<HomeBloc, HomeState>(
    'reads no participation while no round is open',
    setUp: () => todayIs(today()),
    build: build,
    act: (bloc) => bloc.add(const HomeRefreshed()),
    verify: (_) {
      verifyNever(todayRepository.getLive);
      verifyNever(resultsRepository.getHistory);
    },
  );

  blocTest<HomeBloc, HomeState>(
    'keeps reading the results during the silence',
    setUp: () => todayIs(
      today(status: AppStatus.silence, lastClosure: closure),
    ),
    build: build,
    act: (bloc) => bloc.add(const HomeRefreshed()),
    verify: (_) => verify(resultsRepository.getHistory).called(1),
  );

  blocTest<HomeBloc, HomeState>(
    'keeps what the voter has done',
    setUp: () {
      todayIs(today(open: openRound()));
      when(voteRepository.getMyDay).thenAnswer((_) async => voted);
    },
    build: build,
    act: (bloc) => bloc.add(const HomeRefreshed()),
    verify: (bloc) {
      expect((bloc.state as HomeLoaded).myDay, voted);
    },
  );

  blocTest<HomeBloc, HomeState>(
    'the end of the renewal reaches the phone',
    setUp: () {
      todayIs(today(open: openRound()));
      when(voteRepository.getMyDay).thenAnswer(
        (_) async => MyDay(
          votedRound1: true,
          votedRound2: false,
          renewing: true,
          renewalEndsAt: DateTime.utc(2027, 1, 19, 19),
        ),
      );
    },
    build: build,
    act: (bloc) => bloc.add(const HomeRefreshed()),
    verify: (_) => verify(
      () => reminderRepository.syncRenewal(DateTime.utc(2027, 1, 19, 19)),
    ).called(1),
  );

  test('a failure of the voting server keeps the last answer', () async {
    todayIs(today(open: openRound()));
    when(voteRepository.getMyDay).thenAnswer((_) async => voted);
    final bloc = build()..add(const HomeRefreshed());
    await settle();
    await settle();
    when(voteRepository.getMyDay).thenThrow(const VoteUnavailable());

    bloc.add(const HomeRefreshed());
    await settle();
    await settle();

    expect((bloc.state as HomeLoaded).myDay, voted);
    await bloc.close();
  });

  test('a failure the next day forgets the vote of the day before', () async {
    todayIs(today(open: openRound()));
    when(voteRepository.getMyDay).thenAnswer((_) async => voted);
    final bloc = build()..add(const HomeRefreshed());
    await settle();
    await settle();
    todayIs(today(day: '2027-01-13', open: openRound()));
    when(voteRepository.getMyDay).thenThrow(const VoteUnavailable());

    await tickAt(serverNow.add(const Duration(seconds: 30)));

    expect((bloc.state as HomeLoaded).myDay, isNull);
    await bloc.close();
  });

  blocTest<HomeBloc, HomeState>(
    'a silent voting server leaves the day to read again',
    setUp: () {
      todayIs(today(open: openRound()));
      when(voteRepository.getMyDay).thenThrow(const VoteUnavailable());
    },
    build: build,
    act: (bloc) => bloc.add(const HomeRefreshed()),
    expect: () => [
      const HomeLoading(),
      HomeLoaded(
        today: today(open: openRound()),
        deadline: DateTime.utc(2027, 1, 12, 17),
        live: live,
        latest: null,
        candidates: candidatesById,
        myDay: null,
        nextRefresh: serverNow.add(const Duration(seconds: 30)),
      ),
    ],
  );

  blocTest<HomeBloc, HomeState>(
    'says so when today cannot be read',
    setUp: () => when(
      todayRepository.getToday,
    ).thenThrow(const ContentUnavailable()),
    build: build,
    act: (bloc) => bloc.add(const HomeRefreshed()),
    expect: () => [
      const HomeLoading(),
      HomeFailure(nextRefresh: serverNow.add(const Duration(seconds: 30))),
    ],
  );

  blocTest<HomeBloc, HomeState>(
    'asks for an update when the format is too new',
    setUp: () => when(
      todayRepository.getToday,
    ).thenThrow(const UpdateRequired()),
    build: build,
    act: (bloc) => bloc.add(const HomeRefreshed()),
    expect: () => const [HomeLoading(), HomeUpdateRequired()],
  );

  test('a failed refresh keeps the screen and tries again later', () async {
    todayIs(today(open: openRound()));
    final bloc = build()..add(const HomeRefreshed());
    await settle();
    await settle();
    final shown = bloc.state;
    when(todayRepository.getToday).thenThrow(const ContentUnavailable());

    bloc.add(const HomeRefreshed());
    await settle();
    expect(bloc.state, shown);

    todayIs(today(open: openRound()));
    await tickAt(now.add(const Duration(seconds: 29)));
    verify(todayRepository.getToday).called(2);

    await tickAt(now.add(const Duration(seconds: 1)));
    verify(todayRepository.getToday).called(1);
    await bloc.close();
  });

  test('a failure before anything is shown also tries again', () async {
    when(todayRepository.getToday).thenThrow(const ContentUnavailable());
    final bloc = build()..add(const HomeRefreshed());
    await settle();
    expect(
      bloc.state,
      HomeFailure(nextRefresh: serverNow.add(const Duration(seconds: 30))),
    );

    todayIs(today());
    await tickAt(now.add(const Duration(seconds: 30)));

    expect(bloc.state, isA<HomeLoaded>());
    await bloc.close();
  });

  test('a tick before the first reading does nothing', () async {
    todayIs(today());
    final bloc = build();

    await tickAt(now.add(const Duration(hours: 1)));

    verifyNever(todayRepository.getToday);
    await bloc.close();
  });

  test('refreshes after 30 seconds, not before', () async {
    todayIs(today(open: openRound()));
    final bloc = build()..add(const HomeRefreshed());
    await settle();
    await settle();
    clearInteractions(todayRepository);

    await tickAt(serverNow.add(const Duration(seconds: 29)));
    verifyNever(todayRepository.getToday);

    await tickAt(serverNow.add(const Duration(seconds: 30)));
    verify(todayRepository.getToday).called(1);
    await bloc.close();
  });

  test('a known closure waits the usual 30 seconds', () async {
    todayIs(today(open: openRound(), lastClosure: closure));
    final bloc = build()..add(const HomeRefreshed());
    await settle();
    await settle();
    clearInteractions(todayRepository);

    await tickAt(serverNow.add(const Duration(seconds: 29)));
    verifyNever(todayRepository.getToday);
    await bloc.close();
  });

  test('a refresh during a reading waits for it', () async {
    todayIs(today(open: openRound()));
    final bloc = build()..add(const HomeRefreshed());
    await settle();
    await settle();
    final reading = Completer<Today>();
    when(todayRepository.getToday).thenAnswer((_) => reading.future);
    clearInteractions(todayRepository);

    await tickAt(serverNow.add(const Duration(seconds: 30)));
    bloc.add(const HomeRefreshed());
    await settle();
    await settle();
    verify(todayRepository.getToday).called(1);

    todayIs(today(open: openRound()));
    reading.complete(today(open: openRound()));
    await pumpEventQueue();
    verify(todayRepository.getToday).called(1);
    await bloc.close();
  });

  test('an unexpected failure is read again later, not every second', () async {
    // The failure escapes the bloc, so the zone catches it, and the checks
    // run outside of it.
    final errors = <Object>[];
    final done = Completer<HomeBloc>();
    unawaited(
      runZonedGuarded(
        () async {
          todayIs(today(lastClosure: closure));
          final bloc = build()..add(const HomeRefreshed());
          await settle();
          await settle();
          when(resultsRepository.getHistory).thenThrow(StateError('bad file'));
          todayIs(
            today(lastClosure: const Closure(day: '2027-01-12', round: 1)),
          );
          clearInteractions(todayRepository);
          for (var second = 30; second < 36; second++) {
            await tickAt(serverNow.add(Duration(seconds: second)));
          }
          done.complete(bloc);
        },
        (error, _) {
          errors.add(error);
          if (error is! StateError) done.completeError(error);
        },
      ),
    );
    final bloc = await done.future;

    verify(todayRepository.getToday).called(1);
    expect(
      (bloc.state as HomeLoaded).nextRefresh,
      serverNow.add(const Duration(seconds: 60)),
    );
    expect(errors, [isA<StateError>()]);
    await bloc.close();
  });

  test('a tick during a reading starts no second one', () async {
    todayIs(today(open: openRound()));
    final bloc = build()..add(const HomeRefreshed());
    await settle();
    await settle();
    final reading = Completer<Today>();
    when(todayRepository.getToday).thenAnswer((_) => reading.future);
    clearInteractions(todayRepository);

    await tickAt(serverNow.add(const Duration(seconds: 30)));
    await tickAt(serverNow.add(const Duration(seconds: 31)));

    verify(todayRepository.getToday).called(1);
    reading.complete(today(open: openRound()));
    await settle();
    await bloc.close();
  });

  group('each phone draws its own delay', () {
    Future<HomeBloc> openedLate(Today day) async {
      todayIs(day);
      final bloc = build(random: LastRandom())..add(const HomeRefreshed());
      await settle();
      await settle();
      clearInteractions(todayRepository);
      return bloc;
    }

    Future<void> readsAt(HomeBloc bloc, DateTime moment) async {
      await tickAt(moment.subtract(const Duration(seconds: 1)));
      verifyNever(todayRepository.getToday);
      await tickAt(moment);
      verify(todayRepository.getToday).called(1);
      await bloc.close();
    }

    test('up to 9 seconds more than the usual 30', () async {
      final bloc = await openedLate(today(open: openRound()));

      await readsAt(bloc, serverNow.add(const Duration(seconds: 39)));
    });

    test('up to 3 seconds more than 7 after a closing', () async {
      final closes = serverNow.add(const Duration(seconds: 20));
      final bloc = await openedLate(today(open: openRound(closes: closes)));

      await readsAt(bloc, closes.add(const Duration(seconds: 10)));
    });

    test('up to 2 seconds more than 3 while a closing is awaited', () async {
      final closed = serverNow.subtract(const Duration(seconds: 1));
      final bloc = await openedLate(today(open: openRound(closes: closed)));

      await readsAt(bloc, serverNow.add(const Duration(seconds: 5)));
    });
  });

  test('a close deadline moves the refresh just after it', () async {
    final closes = serverNow.add(const Duration(seconds: 20));
    todayIs(today(open: openRound(closes: closes)));
    final bloc = build()..add(const HomeRefreshed());
    await settle();
    await settle();
    clearInteractions(todayRepository);

    await tickAt(closes.add(const Duration(seconds: 6)));
    verifyNever(todayRepository.getToday);

    await tickAt(closes.add(const Duration(seconds: 7)));
    verify(todayRepository.getToday).called(1);
    await bloc.close();
  });

  test('at the second of the closing, the count is under way', () async {
    final closes = serverNow.add(const Duration(seconds: 20));
    todayIs(today(open: openRound(closes: closes)));
    final bloc = build()..add(const HomeRefreshed());
    await settle();
    await settle();
    expect((bloc.state as HomeLoaded).closing, isFalse);
    clearInteractions(todayRepository);

    await tickAt(closes.subtract(const Duration(seconds: 1)));
    expect((bloc.state as HomeLoaded).closing, isFalse);

    await tickAt(closes);
    expect((bloc.state as HomeLoaded).closing, isTrue);
    verifyNever(todayRepository.getToday);
    await bloc.close();
  });

  test('the closing comes at its second, even during a reading', () async {
    final closes = serverNow.add(const Duration(seconds: 20));
    todayIs(today(open: openRound(closes: closes)));
    final bloc = build()..add(const HomeRefreshed());
    await settle();
    await settle();
    final reading = Completer<Today>();
    when(todayRepository.getToday).thenAnswer((_) => reading.future);
    bloc.add(const HomeRefreshed());
    await settle();

    await tickAt(closes);

    expect((bloc.state as HomeLoaded).closing, isTrue);
    reading.complete(today(open: openRound(closes: closes)));
    await bloc.close();
  });

  test('the closing lasts until the next round comes', () async {
    final closed = serverNow.subtract(const Duration(seconds: 1));
    todayIs(today(open: openRound(closes: closed)));
    final bloc = build()..add(const HomeRefreshed());
    await settle();
    await settle();
    expect((bloc.state as HomeLoaded).closing, isTrue);

    final next = serverNow.add(const Duration(hours: 2));
    todayIs(today(open: openRound(round: 2, closes: next)));
    await tickAt(serverNow.add(const Duration(seconds: 3)));
    expect((bloc.state as HomeLoaded).closing, isFalse);
    await bloc.close();
  });

  test('a passed deadline looks again every 3 seconds', () async {
    final closed = serverNow.subtract(const Duration(seconds: 1));
    todayIs(today(open: openRound(closes: closed)));
    final bloc = build()..add(const HomeRefreshed());
    await settle();
    await settle();
    clearInteractions(todayRepository);

    await tickAt(serverNow.add(const Duration(seconds: 2)));
    verifyNever(todayRepository.getToday);

    await tickAt(serverNow.add(const Duration(seconds: 3)));
    verify(todayRepository.getToday).called(1);
    await bloc.close();
  });

  test('the history is only read when a round has closed', () async {
    todayIs(today(lastClosure: closure));
    final bloc = build()..add(const HomeRefreshed());
    await settle();
    await settle();

    bloc.add(const HomeRefreshed());
    await settle();
    await settle();
    verify(resultsRepository.getHistory).called(1);

    todayIs(today(lastClosure: const Closure(day: '2027-01-12', round: 1)));
    when(
      resultsRepository.getHistory,
    ).thenAnswer((_) async => const [closedDay, dayWithFirstRound]);
    bloc.add(const HomeRefreshed());
    await settle();
    await settle();

    verify(resultsRepository.getHistory).called(1);
    expect((bloc.state as HomeLoaded).latest, dayWithFirstRound);
    await bloc.close();
  });

  test('a history older than today is read again soon', () async {
    const newest = Closure(day: '2027-01-12', round: 1);
    todayIs(today(lastClosure: closure));
    final bloc = build()..add(const HomeRefreshed());
    await settle();
    await settle();

    // The cached history does not hold the new round yet.
    todayIs(today(lastClosure: newest));
    bloc.add(const HomeRefreshed());
    await settle();
    await settle();
    expect((bloc.state as HomeLoaded).latest, closedDay);

    when(
      resultsRepository.getHistory,
    ).thenAnswer((_) async => const [closedDay, dayWithFirstRound]);
    await tickAt(now.add(const Duration(seconds: 5)));

    expect((bloc.state as HomeLoaded).latest, dayWithFirstRound);
    await bloc.close();
  });

  test('a history without the closure looks again soon', () async {
    todayIs(today(lastClosure: closure));
    when(resultsRepository.getHistory).thenAnswer((_) async => const []);
    final bloc = build()..add(const HomeRefreshed());
    await settle();
    await settle();
    clearInteractions(todayRepository);

    await tickAt(serverNow.add(const Duration(seconds: 3)));

    verify(todayRepository.getToday).called(1);
    await bloc.close();
  });

  test('a day that holds the closure without its round waits too', () async {
    const empty = DayResult(day: '2027-01-11', winnerId: null, rounds: []);
    when(resultsRepository.getHistory).thenAnswer((_) async => const [empty]);
    todayIs(today(lastClosure: closure));
    final bloc = build()..add(const HomeRefreshed());
    await settle();
    await settle();
    clearInteractions(resultsRepository);

    await tickAt(now.add(const Duration(seconds: 5)));

    verify(resultsRepository.getHistory).called(1);
    await bloc.close();
  });

  test('each reading of today hands over its reminders', () async {
    final reminders = [
      Reminder(
        at: DateTime.utc(2027, 1, 13, 7),
        kind: ReminderKind.voteOpens,
      ),
    ];
    todayIs(today(reminders: reminders));
    final bloc = build()..add(const HomeRefreshed());
    await settle();
    await settle();

    verify(
      () => reminderRepository.sync(reminders, day: '2027-01-12'),
    ).called(1);
    await bloc.close();
  });

  test('a refresh of the page reads the voting server only once', () async {
    todayIs(today(open: openRound()));
    final bloc = build()..add(const HomeRefreshed());
    await settle();
    await settle();

    await tickAt(serverNow.add(const Duration(seconds: 30)));
    await tickAt(serverNow.add(const Duration(seconds: 60)));

    verify(todayRepository.getToday).called(3);
    verify(voteRepository.getMyDay).called(1);
    await bloc.close();
  });

  test('coming back to the app reads the voting server again', () async {
    todayIs(today(open: openRound()));
    final bloc = build()..add(const HomeRefreshed());
    await settle();
    await settle();

    bloc.add(const HomeRefreshed());
    await settle();
    await settle();

    verify(voteRepository.getMyDay).called(2);
    await bloc.close();
  });

  test('a new day reads the voting server again', () async {
    todayIs(today(open: openRound()));
    final bloc = build()..add(const HomeRefreshed());
    await settle();
    await settle();

    todayIs(today(day: '2027-01-13'));
    await tickAt(serverNow.add(const Duration(seconds: 30)));

    verify(voteRepository.getMyDay).called(2);
    await bloc.close();
  });

  test('a failed read is tried again on the next refresh', () async {
    todayIs(today(open: openRound()));
    when(voteRepository.getMyDay).thenThrow(const VoteUnavailable());
    final bloc = build()..add(const HomeRefreshed());
    await settle();
    await settle();

    await tickAt(serverNow.add(const Duration(seconds: 30)));

    verify(voteRepository.getMyDay).called(2);
    await bloc.close();
  });

  group('my own vote', () {
    const notYet = MyDay(
      votedRound1: false,
      votedRound2: false,
      renewing: false,
    );

    int? votersOf(HomeBloc bloc) => switch (bloc.state) {
      HomeLoaded(:final live?) => live.voters,
      _ => null,
    };

    Future<void> refresh(HomeBloc bloc) async {
      bloc.add(const HomeRefreshed());
      await settle();
      await settle();
    }

    setUp(() => todayIs(today(open: openRound(), lastClosure: closure)));

    test('counts at once, until the server catches up, never twice', () async {
      when(voteRepository.getMyDay).thenAnswer((_) async => notYet);
      final bloc = build();
      await refresh(bloc);
      expect(votersOf(bloc), 12);

      bloc.add(const HomeBallotOpened());
      when(voteRepository.getMyDay).thenAnswer((_) async => voted);
      await refresh(bloc);
      expect(votersOf(bloc), 13);

      when(
        todayRepository.getLive,
      ).thenAnswer((_) async => const Live(round: 1, voters: 13));
      await refresh(bloc);
      expect(votersOf(bloc), 13);

      when(
        todayRepository.getLive,
      ).thenAnswer((_) async => const Live(round: 1, voters: 20));
      await refresh(bloc);
      expect(votersOf(bloc), 20);
      await bloc.close();
    });

    test('a ballot opened during a read counts the vote', () async {
      when(voteRepository.getMyDay).thenAnswer((_) async => notYet);
      final bloc = build();
      await refresh(bloc);
      final slow = Completer<Live>();
      when(todayRepository.getLive).thenAnswer((_) => slow.future);
      when(voteRepository.getMyDay).thenAnswer((_) async => voted);

      bloc.add(const HomeRefreshed());
      await settle();
      bloc.add(const HomeBallotOpened());
      await settle();
      slow.complete(live);
      await settle();
      await settle();

      expect(votersOf(bloc), 13);
      await bloc.close();
    });

    test('a renewal was counted before its owner votes', () async {
      when(voteRepository.getMyDay).thenAnswer(
        (_) async => const MyDay(
          votedRound1: false,
          votedRound2: false,
          renewing: true,
        ),
      );
      final bloc = build();
      await refresh(bloc);

      bloc.add(const HomeBallotOpened());
      when(voteRepository.getMyDay).thenAnswer((_) async => voted);
      await refresh(bloc);

      expect(votersOf(bloc), 12);
      await bloc.close();
    });

    test('a count that caught up behind the ballot holds the vote', () async {
      when(voteRepository.getMyDay).thenAnswer((_) async => notYet);
      final bloc = build();
      await refresh(bloc);
      bloc.add(const HomeBallotOpened());

      // The home goes on reading the count while the person is still on
      // the screen of the vote.
      when(
        todayRepository.getLive,
      ).thenAnswer((_) async => const Live(round: 1, voters: 13));
      now = now.add(const Duration(minutes: 1));
      bloc.add(const HomeTicked());
      await settle();
      await settle();
      expect(votersOf(bloc), 13);

      when(voteRepository.getMyDay).thenAnswer((_) async => voted);
      await refresh(bloc);

      expect(votersOf(bloc), 13);
      await bloc.close();
    });

    test('who signs in to vote counts at once', () async {
      final bloc = build();
      await refresh(bloc);
      bloc.add(const HomeBallotOpened());

      when(voteRepository.getMyDay).thenAnswer((_) async => voted);
      await refresh(bloc);

      expect(votersOf(bloc), 13);
      await bloc.close();
    });

    test('who leaves the ballot still signed out adds nobody', () async {
      final bloc = build();
      await refresh(bloc);
      bloc.add(const HomeBallotOpened());

      await refresh(bloc);

      expect(votersOf(bloc), 12);
      await bloc.close();
    });

    test('a vote found at the opening is already counted', () async {
      when(voteRepository.getMyDay).thenAnswer((_) async => voted);
      final bloc = build();
      await refresh(bloc);
      await refresh(bloc);

      expect(votersOf(bloc), 12);
      await bloc.close();
    });

    test('a vote of another round does not count in this one', () async {
      when(voteRepository.getMyDay).thenAnswer((_) async => notYet);
      final bloc = build();
      await refresh(bloc);
      bloc.add(const HomeBallotOpened());
      when(voteRepository.getMyDay).thenAnswer((_) async => voted);
      await refresh(bloc);
      expect(votersOf(bloc), 13);

      todayIs(today(open: openRound(round: 2), lastClosure: closure));
      when(
        todayRepository.getLive,
      ).thenAnswer((_) async => const Live(round: 2, voters: 5));
      await refresh(bloc);

      expect(votersOf(bloc), 5);
      await bloc.close();
    });
  });
}
