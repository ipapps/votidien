import 'dart:async';
import 'dart:math';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/domain/models/today.dart';
import 'package:votidien/ui/features/site/bloc/site_bloc.dart';

import '../../../../helpers/fixtures.dart';

void main() {
  late MockTodayRepository todayRepository;
  late MockResultsRepository resultsRepository;
  late MockCandidateRepository candidateRepository;
  late List<SiteBloc> built;
  late DateTime now;

  const live = Live(round: 1, voters: 12);
  const closure = Closure(day: '2027-01-11', round: 2);

  SiteBloc build({Random? random}) {
    final bloc = SiteBloc(
      todayRepository: todayRepository,
      resultsRepository: resultsRepository,
      candidateRepository: candidateRepository,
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
      if (!bloc.isClosed) bloc.add(const SiteTicked());
    }
    await settle();
    await settle();
  }

  Future<SiteBloc> opened() async {
    final bloc = build()..add(const SiteRefreshed());
    await settle();
    await settle();
    return bloc;
  }

  setUp(() {
    todayRepository = MockTodayRepository();
    resultsRepository = MockResultsRepository();
    candidateRepository = MockCandidateRepository();
    built = [];
    now = serverNow;
    when(
      candidateRepository.getCandidatesById,
    ).thenAnswer((_) async => candidatesById);
    when(todayRepository.getLive).thenAnswer((_) async => live);
    when(
      resultsRepository.getHistory,
    ).thenAnswer((_) async => const [closedDay]);
  });

  group('the voting page', () {
    late MockWebVoteRepository votes;

    const notVoted = MyDay(
      votedRound1: false,
      votedRound2: false,
      renewing: false,
    );
    const voted = MyDay(votedRound1: true, votedRound2: false, renewing: false);

    Future<SiteBloc> openedToVote() async {
      final bloc = SiteBloc(
        todayRepository: todayRepository,
        resultsRepository: resultsRepository,
        candidateRepository: candidateRepository,
        voteRepository: votes,
        now: () => now,
        random: ZeroRandom(),
      )..add(const SiteRefreshed());
      built.add(bloc);
      addTearDown(bloc.close);
      await settle();
      await settle();
      return bloc;
    }

    setUp(() {
      votes = MockWebVoteRepository();
      when(votes.getMyDay).thenAnswer((_) async => notVoted);
      todayIs(today(open: openRound()));
    });

    test('knows what its visitor has done today', () async {
      final bloc = await openedToVote();

      final state = bloc.state as SiteLoaded;
      expect(state.voting, SiteVoting.open);
      expect(state.myDay, notVoted);
    });

    test('asks the voting server once, not at each refresh', () async {
      await openedToVote();
      await tickAt(now.add(const Duration(seconds: 30)));

      verify(todayRepository.getToday).called(2);
      verify(votes.getMyDay).called(1);
    });

    test('asks nothing while no round is open', () async {
      todayIs(today());
      final bloc = await openedToVote();

      expect((bloc.state as SiteLoaded).voting, SiteVoting.open);
      verifyNever(votes.getMyDay);
    });

    test('a vote shows, and counts, as soon as the page is back', () async {
      final bloc = await openedToVote();
      when(votes.getMyDay).thenAnswer((_) async => voted);

      bloc
        ..add(const SiteBallotOpened())
        ..add(const SiteRefreshed());
      await settle();
      await settle();

      final state = bloc.state as SiteLoaded;
      expect(state.myDay, voted);
      expect(state.live, const Live(round: 1, voters: 13));
    });

    test('a renewal found at the sign-in was already counted', () async {
      when(votes.getMyDay).thenAnswer((_) async => null);
      final bloc = await openedToVote();
      when(votes.getMyDay).thenAnswer(
        (_) async => const MyDay(
          votedRound1: true,
          votedRound2: false,
          renewing: true,
        ),
      );

      bloc
        ..add(const SiteBallotOpened())
        ..add(const SiteRefreshed());
      await settle();
      await settle();

      expect(
        (bloc.state as SiteLoaded).live,
        const Live(round: 1, voters: 12),
      );
    });

    test('who signs in to vote counts at once', () async {
      when(votes.getMyDay).thenAnswer((_) async => null);
      final bloc = await openedToVote();
      when(votes.getMyDay).thenAnswer((_) async => voted);

      bloc
        ..add(const SiteBallotOpened())
        ..add(const SiteRefreshed());
      await settle();
      await settle();

      expect(
        (bloc.state as SiteLoaded).live,
        const Live(round: 1, voters: 13),
      );
    });

    test('who leaves the ballot still signed out adds nobody', () async {
      when(votes.getMyDay).thenAnswer((_) async => null);
      final bloc = await openedToVote();

      bloc
        ..add(const SiteBallotOpened())
        ..add(const SiteRefreshed());
      await settle();
      await settle();

      expect(
        (bloc.state as SiteLoaded).live,
        const Live(round: 1, voters: 12),
      );
    });

    test('a website that closes forgets what was known', () async {
      when(votes.getMyDay).thenAnswer((_) async => voted);
      final bloc = await openedToVote();
      when(votes.getMyDay).thenThrow(const WebVoteClosed());

      bloc.add(const SiteRefreshed());
      await settle();
      await settle();

      final state = bloc.state as SiteLoaded;
      expect(state.voting, SiteVoting.closed);
      expect(state.myDay, isNull);
    });

    test('says that the website is closed, until it opens again', () async {
      when(votes.getMyDay).thenThrow(const WebVoteClosed());
      final bloc = await openedToVote();
      expect((bloc.state as SiteLoaded).voting, SiteVoting.closed);

      await tickAt(now.add(const Duration(seconds: 30)));
      verify(votes.getMyDay).called(1);

      when(votes.getMyDay).thenAnswer((_) async => null);
      bloc.add(const SiteRefreshed());
      await settle();
      await settle();
      expect((bloc.state as SiteLoaded).voting, SiteVoting.open);
    });

    test('a silent server keeps the last answer and is asked again', () async {
      when(votes.getMyDay).thenThrow(const VoteUnavailable());
      final bloc = await openedToVote();
      expect((bloc.state as SiteLoaded).voting, SiteVoting.open);
      expect((bloc.state as SiteLoaded).myDay, isNull);

      when(votes.getMyDay).thenAnswer((_) async => voted);
      await tickAt(now.add(const Duration(seconds: 30)));

      expect((bloc.state as SiteLoaded).myDay, voted);
    });

    test('a silent server the next day forgets the day before', () async {
      when(votes.getMyDay).thenAnswer((_) async => voted);
      final bloc = await openedToVote();
      todayIs(today(day: '2027-01-13', open: openRound()));
      when(votes.getMyDay).thenThrow(const VoteUnavailable());

      await tickAt(now.add(const Duration(seconds: 30)));

      expect((bloc.state as SiteLoaded).myDay, isNull);
    });

    test('a new day before the opening forgets the day before', () async {
      when(votes.getMyDay).thenAnswer((_) async => voted);
      final bloc = await openedToVote();
      todayIs(today(day: '2027-01-13'));

      await tickAt(now.add(const Duration(seconds: 30)));

      expect((bloc.state as SiteLoaded).myDay, isNull);
      verify(votes.getMyDay).called(1);
    });

    test('opening the ballot keeps the rhythm of the page', () async {
      final bloc = await openedToVote();
      bloc.add(const SiteBallotOpened());
      await settle();
      clearInteractions(todayRepository);

      await tickAt(now.add(const Duration(seconds: 30)));

      verify(todayRepository.getToday).called(1);
    });

    test('a ballot opened during a read counts the vote', () async {
      final bloc = await openedToVote();
      final slow = Completer<Live>();
      when(todayRepository.getLive).thenAnswer((_) => slow.future);
      when(votes.getMyDay).thenAnswer((_) async => voted);

      bloc.add(const SiteRefreshed());
      await settle();
      bloc.add(const SiteBallotOpened());
      await settle();
      slow.complete(live);
      await settle();
      await settle();

      expect(
        (bloc.state as SiteLoaded).live,
        const Live(round: 1, voters: 13),
      );
    });
  });

  blocTest<SiteBloc, SiteState>(
    'shows the open round, its participation and the last results',
    setUp: () => todayIs(today(open: openRound(), lastClosure: closure)),
    build: build,
    act: (bloc) => bloc.add(const SiteRefreshed()),
    expect: () => [
      const SiteLoading(),
      SiteLoaded(
        today: today(open: openRound(), lastClosure: closure),
        deadline: DateTime.utc(2027, 1, 12, 17),
        live: live,
        latest: closedDay,
        candidates: candidatesById,
        history: const [closedDay],
        nextRefresh: serverNow.add(const Duration(seconds: 30)),
      ),
    ],
  );

  blocTest<SiteBloc, SiteState>(
    'the deadline follows the clock of the server, not of the browser',
    setUp: () {
      now = serverNow.add(const Duration(minutes: 3));
      todayIs(today(open: openRound()));
    },
    build: build,
    act: (bloc) => bloc.add(const SiteRefreshed()),
    verify: (bloc) => expect(
      (bloc.state as SiteLoaded).deadline,
      DateTime.utc(2027, 1, 12, 17, 3),
    ),
  );

  blocTest<SiteBloc, SiteState>(
    'reads no participation and no history before anything is open or closed',
    setUp: () => todayIs(today()),
    build: build,
    act: (bloc) => bloc.add(const SiteRefreshed()),
    expect: () => [
      const SiteLoading(),
      SiteLoaded(
        today: today(),
        deadline: null,
        live: null,
        latest: null,
        candidates: candidatesById,
        history: const [],
        nextRefresh: serverNow.add(const Duration(seconds: 30)),
      ),
    ],
    verify: (_) {
      verifyNever(todayRepository.getLive);
      verifyNever(resultsRepository.getHistory);
    },
  );

  blocTest<SiteBloc, SiteState>(
    'says so when today cannot be read',
    setUp: () => when(
      todayRepository.getToday,
    ).thenThrow(const ContentUnavailable()),
    build: build,
    act: (bloc) => bloc.add(const SiteRefreshed()),
    expect: () => [
      const SiteLoading(),
      SiteFailure(nextRefresh: serverNow.add(const Duration(seconds: 30))),
    ],
  );

  blocTest<SiteBloc, SiteState>(
    'asks for the new site when the format is too new',
    setUp: () => when(
      todayRepository.getToday,
    ).thenThrow(const UpdateRequired()),
    build: build,
    act: (bloc) => bloc.add(const SiteRefreshed()),
    expect: () => const [SiteLoading(), SiteUpdateRequired()],
  );

  test('a failed refresh keeps the page and tries again later', () async {
    todayIs(today(open: openRound()));
    final bloc = await opened();
    final shown = bloc.state;

    when(todayRepository.getToday).thenThrow(const ContentUnavailable());
    bloc.add(const SiteRefreshed());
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
    final bloc = build()..add(const SiteRefreshed());
    await settle();
    expect(
      bloc.state,
      SiteFailure(nextRefresh: serverNow.add(const Duration(seconds: 30))),
    );

    todayIs(today());
    await tickAt(now.add(const Duration(seconds: 30)));
    expect(bloc.state, isA<SiteLoaded>());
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
    final bloc = await opened();
    clearInteractions(todayRepository);

    await tickAt(serverNow.add(const Duration(seconds: 29)));
    verifyNever(todayRepository.getToday);
    await tickAt(serverNow.add(const Duration(seconds: 30)));
    verify(todayRepository.getToday).called(1);
    verify(todayRepository.getLive).called(1);
    await bloc.close();
  });

  test('a known closure waits the usual 30 seconds', () async {
    todayIs(today(open: openRound(), lastClosure: closure));
    final bloc = await opened();
    clearInteractions(todayRepository);

    await tickAt(serverNow.add(const Duration(seconds: 29)));
    verifyNever(todayRepository.getToday);
    await bloc.close();
  });

  test('a refresh during a reading waits for it', () async {
    todayIs(today(open: openRound()));
    final bloc = build()..add(const SiteRefreshed());
    await settle();
    await settle();
    final reading = Completer<Today>();
    when(todayRepository.getToday).thenAnswer((_) => reading.future);
    clearInteractions(todayRepository);

    await tickAt(serverNow.add(const Duration(seconds: 30)));
    bloc.add(const SiteRefreshed());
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
    final done = Completer<SiteBloc>();
    unawaited(
      runZonedGuarded(
        () async {
          todayIs(today(lastClosure: closure));
          final bloc = build()..add(const SiteRefreshed());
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
      (bloc.state as SiteLoaded).nextRefresh,
      serverNow.add(const Duration(seconds: 60)),
    );
    expect(errors, [isA<StateError>()]);
    await bloc.close();
  });

  test('a tick during a reading starts no second one', () async {
    todayIs(today(open: openRound()));
    final bloc = await opened();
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

  group('each browser draws its own delay', () {
    Future<SiteBloc> openedLate(Today day) async {
      todayIs(day);
      final bloc = build(random: LastRandom())..add(const SiteRefreshed());
      await settle();
      await settle();
      clearInteractions(todayRepository);
      return bloc;
    }

    Future<void> readsAt(SiteBloc bloc, DateTime moment) async {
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

    test('up to 6 seconds more than 8 after a closing', () async {
      final closes = serverNow.add(const Duration(seconds: 20));
      final bloc = await openedLate(today(open: openRound(closes: closes)));

      await readsAt(bloc, closes.add(const Duration(seconds: 14)));
    });

    test('up to 4 seconds more than 5 while a closing is awaited', () async {
      final closed = serverNow.subtract(const Duration(seconds: 1));
      final bloc = await openedLate(today(open: openRound(closes: closed)));

      await readsAt(bloc, serverNow.add(const Duration(seconds: 9)));
    });
  });

  group('a loaded page awaits a vote', () {
    SiteLoaded page({
      bool open = true,
      SiteVoting voting = SiteVoting.open,
      MyDay? myDay,
    }) {
      return SiteLoaded(
        today: today(open: open ? openRound() : null),
        deadline: null,
        live: live,
        latest: null,
        candidates: candidatesById,
        history: const [],
        voting: voting,
        myDay: myDay,
      );
    }

    const voted = MyDay(votedRound1: true, votedRound2: false, renewing: false);

    test('from a visitor not yet signed in', () {
      expect(page().awaitsVote, isTrue);
    });

    test('not once the visitor voted', () {
      expect(page(myDay: voted).awaitsVote, isFalse);
    });

    test('not while the website does not vote', () {
      expect(page(voting: SiteVoting.closed).awaitsVote, isFalse);
      expect(page(voting: SiteVoting.none).awaitsVote, isFalse);
    });

    test('not between two rounds', () {
      expect(page(open: false).awaitsVote, isFalse);
    });
  });

  test('a close deadline moves the refresh just after it', () async {
    final closes = serverNow.add(const Duration(seconds: 20));
    todayIs(today(open: openRound(closes: closes)));
    final bloc = await opened();
    clearInteractions(todayRepository);

    await tickAt(closes.add(const Duration(seconds: 7)));
    verifyNever(todayRepository.getToday);
    await tickAt(closes.add(const Duration(seconds: 8)));
    verify(todayRepository.getToday).called(1);
    await bloc.close();
  });

  test('a passed deadline looks again every 5 seconds', () async {
    final closed = serverNow.subtract(const Duration(seconds: 1));
    todayIs(today(open: openRound(closes: closed)));
    final bloc = await opened();
    clearInteractions(todayRepository);

    await tickAt(serverNow.add(const Duration(seconds: 4)));
    verifyNever(todayRepository.getToday);
    await tickAt(serverNow.add(const Duration(seconds: 5)));
    verify(todayRepository.getToday).called(1);
    await bloc.close();
  });

  test('the history is only read when a round has closed', () async {
    todayIs(today(lastClosure: closure));
    final bloc = await opened();
    bloc.add(const SiteRefreshed());
    await settle();
    await settle();
    verify(resultsRepository.getHistory).called(1);

    todayIs(today(lastClosure: const Closure(day: '2027-01-12', round: 1)));
    when(
      resultsRepository.getHistory,
    ).thenAnswer((_) async => const [closedDay, dayWithFirstRound]);
    bloc.add(const SiteRefreshed());
    await settle();
    await settle();
    verify(resultsRepository.getHistory).called(1);
    expect((bloc.state as SiteLoaded).latest, dayWithFirstRound);
    expect((bloc.state as SiteLoaded).history, const [
      closedDay,
      dayWithFirstRound,
    ]);
    await bloc.close();
  });

  test('a history older than today is read again soon', () async {
    todayIs(today(lastClosure: closure));
    final bloc = await opened();

    // The cached history does not hold the new round yet.
    todayIs(today(lastClosure: const Closure(day: '2027-01-12', round: 1)));
    bloc.add(const SiteRefreshed());
    await settle();
    await settle();
    expect((bloc.state as SiteLoaded).latest, closedDay);

    when(
      resultsRepository.getHistory,
    ).thenAnswer((_) async => const [closedDay, dayWithFirstRound]);
    await tickAt(now.add(const Duration(seconds: 5)));
    expect((bloc.state as SiteLoaded).latest, dayWithFirstRound);
    await bloc.close();
  });

  test('a history without the closure looks again soon', () async {
    todayIs(today(lastClosure: closure));
    when(resultsRepository.getHistory).thenAnswer((_) async => const []);
    final bloc = build()..add(const SiteRefreshed());
    await settle();
    await settle();
    clearInteractions(todayRepository);

    await tickAt(serverNow.add(const Duration(seconds: 5)));

    verify(todayRepository.getToday).called(1);
    await bloc.close();
  });

  test('a day that holds the closure without its round waits too', () async {
    const empty = DayResult(day: '2027-01-11', winnerId: null, rounds: []);
    when(resultsRepository.getHistory).thenAnswer((_) async => const [empty]);
    todayIs(today(lastClosure: closure));
    final bloc = await opened();
    clearInteractions(resultsRepository);

    await tickAt(now.add(const Duration(seconds: 5)));
    verify(resultsRepository.getHistory).called(1);
    await bloc.close();
  });
}
