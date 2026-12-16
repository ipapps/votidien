import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/data/repositories/reminder_repository.dart';
import 'package:votidien/data/repositories/results_repository.dart';
import 'package:votidien/data/repositories/today_repository.dart';
import 'package:votidien/data/repositories/vote_repository.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/domain/models/today.dart';
import 'package:votidien/ui/core/bar_race.dart';
import 'package:votidien/ui/core/ceremony_parts.dart';
import 'package:votidien/ui/core/day_strip.dart';
import 'package:votidien/ui/core/duel_race.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/pills.dart';
import 'package:votidien/ui/core/round_tabs.dart';
import 'package:votidien/ui/core/side_by_side.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/features/home/bloc/home_bloc.dart';
import 'package:votidien/ui/features/home/views/home_page.dart';
import 'package:votidien/ui/features/home/views/latest_results.dart';
import 'package:votidien/ui/features/home/views/live_panel.dart';
import 'package:votidien/ui/features/home/views/open_vote.dart';

import '../../../../helpers/fixtures.dart';
import '../../../../helpers/routed.dart';

class MockHomeBloc extends MockBloc<HomeEvent, HomeState> implements HomeBloc {}

void main() {
  late MockHomeBloc bloc;

  const closure = Closure(day: '2027-01-11', round: 2);
  const voted = MyDay(votedRound1: true, votedRound2: false, renewing: false);
  const renewing = MyDay(
    votedRound1: false,
    votedRound2: false,
    renewing: true,
  );

  HomeLoaded loaded(
    Today day, {
    MyDay? myDay,
    bool hasResults = false,
    bool closing = false,
  }) {
    return HomeLoaded(
      today: day,
      deadline: DateTime.now().add(const Duration(hours: 1)),
      live: const Live(round: 1, voters: 12345),
      latest: hasResults ? closedDay : null,
      candidates: candidatesById,
      myDay: myDay,
      closing: closing,
    );
  }

  Future<void> pumpView(WidgetTester tester, HomeState state) async {
    when(() => bloc.state).thenReturn(state);
    await tester.pumpWidget(
      routed(
        BlocProvider<HomeBloc>.value(value: bloc, child: const HomeView()),
      ),
    );
    await tester.pump();
  }

  /// The tab of the duel, not the round of the same name on the strip.
  final secondTab = find.descendant(
    of: find.byType(RoundTabs),
    matching: find.text('2nd tour'),
  );

  setUp(() => bloc = MockHomeBloc());

  group('on a tablet', () {
    void width(WidgetTester tester, double width) {
      tester.view
        ..physicalSize = Size(width, 1032)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    testWidgets('from 900 wide, the day and the results stand side by side', (
      tester,
    ) async {
      width(tester, 900);
      await pumpView(
        tester,
        loaded(
          today(
            open: openRound(),
            lastClosure: const Closure(day: '2027-01-11', round: 2),
          ),
          hasResults: true,
        ),
      );

      final side = find.byType(SideBySide);
      expect(side, findsOneWidget);
      expect(
        find.descendant(of: side, matching: find.byType(LivePanel)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: side, matching: find.byType(LatestResults)),
        findsOneWidget,
      );
    });

    testWidgets('below, they follow each other in one column', (tester) async {
      width(tester, 899);
      await pumpView(
        tester,
        loaded(
          today(
            open: openRound(),
            lastClosure: const Closure(day: '2027-01-11', round: 2),
          ),
          hasResults: true,
        ),
      );

      expect(find.byType(SideBySide), findsNothing);
      expect(
        tester.getRect(find.byType(LatestResults)).top,
        greaterThan(tester.getRect(find.byType(LivePanel)).bottom),
      );
    });

    testWidgets('without results, the day stands alone', (tester) async {
      width(tester, 1376);
      await pumpView(tester, loaded(today(open: openRound())));

      expect(find.byType(LivePanel), findsOneWidget);
      expect(find.byType(LatestResults), findsNothing);
    });
  });

  testWidgets('the page loads the day on its own', (tester) async {
    final todayRepository = MockTodayRepository();
    final resultsRepository = MockResultsRepository();
    final candidateRepository = MockCandidateRepository();
    final voteRepository = MockVoteRepository();
    when(todayRepository.getToday).thenAnswer((_) async => today());
    when(
      candidateRepository.getCandidatesById,
    ).thenAnswer((_) async => candidatesById);
    when(voteRepository.getMyDay).thenAnswer((_) async => null);
    final reminderRepository = MockReminderRepository();
    when(
      () => reminderRepository.sync(any(), day: any(named: 'day')),
    ).thenAnswer((_) async {});
    when(() => reminderRepository.syncRenewal(any())).thenAnswer((_) async {});

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<TodayRepository>.value(value: todayRepository),
          RepositoryProvider<ResultsRepository>.value(
            value: resultsRepository,
          ),
          RepositoryProvider<CandidateRepository>.value(
            value: candidateRepository,
          ),
          RepositoryProvider<VoteRepository>.value(value: voteRepository),
          RepositoryProvider<ReminderRepository>.value(
            value: reminderRepository,
          ),
        ],
        child: routed(const HomePage()),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Vote fermé'), findsOneWidget);
  });

  testWidgets('shows a progress indicator while loading', (tester) async {
    await pumpView(tester, const HomeLoading());

    expect(find.byType(LoadingView), findsOneWidget);
  });

  testWidgets('retries after a failure', (tester) async {
    await pumpView(tester, const HomeFailure());

    await tester.tap(find.text('Réessayer'));

    verify(() => bloc.add(const HomeRefreshed())).called(1);
  });

  testWidgets('coming back to the app refreshes the day', (tester) async {
    await pumpView(tester, const HomeLoading());

    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);

    verify(() => bloc.add(const HomeRefreshed())).called(1);
  });

  testWidgets('each second goes to the screen while it shows', (tester) async {
    await pumpView(tester, const HomeLoading());

    await tester.pump(const Duration(seconds: 2));

    verify(() => bloc.add(const HomeTicked())).called(2);
  });

  testWidgets('a format too new leads to the update screen', (tester) async {
    when(() => bloc.state).thenReturn(const HomeLoading());
    whenListen(
      bloc,
      Stream<HomeState>.value(const HomeUpdateRequired()),
      initialState: const HomeLoading(),
    );
    await tester.pumpWidget(
      routed(
        BlocProvider<HomeBloc>.value(value: bloc, child: const HomeView()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('page /mise-a-jour'), findsOneWidget);
  });

  group('an open round', () {
    testWidgets('shows the participation and the way to vote', (tester) async {
      await pumpView(tester, loaded(today(open: openRound())));

      expect(find.text("Aujourd'hui"), findsOneWidget);
      expect(find.text('mardi 12 janvier'), findsOneWidget);
      expect(find.byType(DayStrip), findsOneWidget);
      expect(find.text('1er tour en cours'), findsNothing);
      expect(find.text(thousandsText(12345)), findsOneWidget);
      expect(find.text('votants'), findsOneWidget);
      expect(find.text('Fin dans'), findsOneWidget);
      expect(find.text('VOTIDIEN'), findsNothing);
      expect(find.byType(LiveDot), findsOneWidget);
      expect(find.text('Voter au 1er tour'), findsOneWidget);
      expect(find.text('Je vote'), findsNothing);
      expect(find.byType(VotedWatermark), findsNothing);
    });

    testWidgets('the strip shows the two rounds of the day', (tester) async {
      await pumpView(tester, loaded(today(open: openRound())));

      final strip = tester.widget<DayStrip>(find.byType(DayStrip));
      expect(strip.segments.map((segment) => segment.step), [
        RoundStep.live,
        RoundStep.coming,
      ]);
      expect(find.text('8h'), findsOneWidget);
      expect(find.text('18h'), findsOneWidget);
      expect(find.text('20h'), findsOneWidget);
    });

    testWidgets('between the real rounds, the duel is the only round', (
      tester,
    ) async {
      await pumpView(
        tester,
        loaded(today(open: openRound(round: 2), duelOnly: true)),
      );

      final strip = tester.widget<DayStrip>(find.byType(DayStrip));
      final segment = strip.segments.single;
      expect(
        (segment.round, segment.opens, segment.closes),
        (
          2,
          '08:00',
          '20:00',
        ),
      );
      expect(find.text('1er tour'), findsNothing);
      expect(find.text('Voter au 2nd tour'), findsOneWidget);
    });

    testWidgets('a single voter keeps the singular', (tester) async {
      final state = loaded(today(open: openRound()));
      await pumpView(
        tester,
        HomeLoaded(
          today: state.today,
          deadline: state.deadline,
          live: const Live(round: 1, voters: 1),
          latest: null,
          candidates: candidatesById,
          myDay: null,
        ),
      );

      expect(find.text('votant'), findsOneWidget);
    });

    testWidgets('shows no score of the day', (tester) async {
      await pumpView(tester, loaded(today(open: openRound())));

      expect(find.textContaining('%'), findsNothing);
    });

    testWidgets('the second round says so', (tester) async {
      await pumpView(tester, loaded(today(open: openRound(round: 2))));

      final strip = tester.widget<DayStrip>(find.byType(DayStrip));
      expect(strip.segments.map((segment) => segment.step), [
        RoundStep.done,
        RoundStep.live,
      ]);
      expect(find.text('Voter au 2nd tour'), findsOneWidget);
      expect(find.text('Fin dans'), findsOneWidget);
    });

    testWidgets('voting opens the ballot, then refreshes', (tester) async {
      await pumpView(tester, loaded(today(open: openRound())));

      await tester.tap(find.text('Voter au 1er tour'));
      await tester.pumpAndSettle();
      expect(find.text('page /vote'), findsOneWidget);
      verify(() => bloc.add(const HomeBallotOpened())).called(1);

      await tester.tap(find.text('Fermer'));
      await tester.pumpAndSettle();
      verify(() => bloc.add(const HomeRefreshed())).called(1);
    });

    testWidgets('at its closing, a round says the count is under way', (
      tester,
    ) async {
      await pumpView(tester, loaded(today(open: openRound()), closing: true));

      expect(find.text('1er tour terminé'), findsOneWidget);
      expect(find.text('Calcul en cours…'), findsOneWidget);
      expect(find.text('Voter au 1er tour'), findsNothing);
      expect(find.text('Fin dans'), findsNothing);
    });

    testWidgets('a voter who voted sees it', (tester) async {
      await pumpView(
        tester,
        loaded(today(open: openRound()), myDay: voted),
      );

      final stamp = tester.widget<CeremonyStamp>(find.byType(CeremonyStamp));
      expect(stamp.size, 36);
      expect(find.byType(VotedWatermark), findsOneWidget);
      expect(find.text('Résultats à 18h'), findsOneWidget);
      expect(find.text('Voter au 1er tour'), findsNothing);
    });

    testWidgets('the watermark stays silent for a screen reader', (
      tester,
    ) async {
      await pumpView(
        tester,
        loaded(today(open: openRound()), myDay: voted),
      );

      final silent = tester.widget<ExcludeSemantics>(
        find.descendant(
          of: find.byType(VotedWatermark),
          matching: find.byType(ExcludeSemantics),
        ),
      );
      expect(silent.excluding, isTrue);
      expect(find.bySemanticsLabel(RegExp('A voté')), findsOneWidget);
    });

    testWidgets('a vote still counted at the closing has no watermark', (
      tester,
    ) async {
      await pumpView(
        tester,
        loaded(today(open: openRound()), myDay: voted, closing: true),
      );

      expect(find.byType(VotedWatermark), findsNothing);
    });

    testWidgets('having voted at the first round leaves the second', (
      tester,
    ) async {
      await pumpView(
        tester,
        loaded(today(open: openRound(round: 2)), myDay: voted),
      );

      expect(find.text('Voter au 2nd tour'), findsOneWidget);
      expect(find.byType(VotedWatermark), findsNothing);
    });

    testWidgets("a renewal says yesterday's vote is renewed", (tester) async {
      await pumpView(
        tester,
        loaded(today(open: openRound()), myDay: renewing),
      );

      expect(find.text("Vote d'hier reconduit"), findsOneWidget);
      expect(find.text('Ou revoter pour le 1er tour'), findsOneWidget);
      expect(find.text('Voter au 1er tour'), findsNothing);
      expect(find.byType(VotedWatermark), findsNothing);
    });

    testWidgets('a renewal leaves a way to vote again', (tester) async {
      await pumpView(
        tester,
        loaded(today(open: openRound()), myDay: renewing),
      );

      await tester.tap(find.text('Ou revoter pour le 1er tour'));
      await tester.pumpAndSettle();

      expect(find.text('page /vote'), findsOneWidget);
    });

    testWidgets('the duel keeps its button, even with a renewal', (
      tester,
    ) async {
      await pumpView(
        tester,
        loaded(today(open: openRound(round: 2)), myDay: renewing),
      );

      expect(find.text('Voter au 2nd tour'), findsOneWidget);
      expect(find.textContaining('reconduit'), findsNothing);
    });

    testWidgets('a vote of the day comes before the renewal', (tester) async {
      await pumpView(
        tester,
        loaded(
          today(open: openRound()),
          myDay: const MyDay(
            votedRound1: true,
            votedRound2: false,
            renewing: true,
          ),
        ),
      );

      expect(find.byType(CeremonyStamp), findsOneWidget);
      expect(find.textContaining('reconduit'), findsNothing);
    });

    testWidgets('a time skipped by the clock has no countdown', (tester) async {
      final state = HomeLoaded(
        today: today(
          open: const OpenRound(
            round: 1,
            closesAt: '02:30',
            closesAtInstant: null,
          ),
        ),
        deadline: null,
        live: null,
        latest: null,
        candidates: const {},
        myDay: null,
      );

      await pumpView(tester, state);

      expect(find.text('Fin dans'), findsNothing);
      expect(find.text('0'), findsOneWidget);
    });
  });

  group('a closed vote', () {
    testWidgets('before the opening', (tester) async {
      await pumpView(tester, loaded(today()));

      expect(find.text('Vote fermé'), findsOneWidget);
      expect(find.text('Ouverture à 8h.'), findsOneWidget);
      final strip = tester.widget<DayStrip>(find.byType(DayStrip));
      expect(strip.segments.map((segment) => segment.step), [
        RoundStep.coming,
        RoundStep.coming,
      ]);
    });

    testWidgets('after the evening', (tester) async {
      await pumpView(
        tester,
        loaded(
          today(lastClosure: const Closure(day: '2027-01-12', round: 2)),
        ),
      );

      expect(find.text('Prochain vote demain à 8h.'), findsOneWidget);
      final strip = tester.widget<DayStrip>(find.byType(DayStrip));
      expect(strip.segments.map((segment) => segment.step), [
        RoundStep.done,
        RoundStep.done,
      ]);
    });

    testWidgets('after the first round only, it opens again today', (
      tester,
    ) async {
      await pumpView(
        tester,
        loaded(
          today(lastClosure: const Closure(day: '2027-01-12', round: 1)),
        ),
      );

      expect(find.text('Ouverture à 8h.'), findsOneWidget);
    });

    testWidgets('during a pause', (tester) async {
      await pumpView(tester, loaded(today(status: AppStatus.paused)));

      expect(find.text('Vote suspendu'), findsOneWidget);
      expect(find.byType(DayStrip), findsNothing);
    });

    testWidgets('after the election', (tester) async {
      await pumpView(tester, loaded(today(status: AppStatus.finished)));

      expect(find.text('Baromètre terminé'), findsOneWidget);
    });

    testWidgets('the silence hides everything', (tester) async {
      await pumpView(
        tester,
        loaded(today(status: AppStatus.silence), hasResults: true),
      );

      expect(find.byType(SilenceView), findsOneWidget);
      expect(find.textContaining('%'), findsNothing);
    });
  });

  group('the last results', () {
    testWidgets("show yesterday's first round first, without a warning", (
      tester,
    ) async {
      await pumpView(
        tester,
        loaded(today(lastClosure: closure), hasResults: true),
      );

      expect(find.text("Résultats d'hier"), findsNothing);
      expect(find.text('Hier soir'), findsOneWidget);
      expect(find.text('lundi 11 janvier'), findsOneWidget);
      expect(find.byType(BarRace), findsOneWidget);
      expect(find.text('Alix Moreau'), findsOneWidget);
      expect(find.text('Président du jour'), findsNothing);
      expect(find.textContaining('sondage'), findsNothing);
      expect(find.byTooltip('Partager le 1er tour'), findsOneWidget);
    });

    testWidgets('the second round tab shows the winner of the evening', (
      tester,
    ) async {
      await pumpView(
        tester,
        loaded(today(lastClosure: closure), hasResults: true),
      );

      await tester.tap(secondTab);
      await tester.pump();

      expect(find.byType(BarRace), findsNothing);
      expect(find.byType(DuelRace), findsOneWidget);
      expect(find.text(alix.elected), findsOneWidget);
      expect(find.text('Président du jour'), findsNothing);
      expect(find.text('Moreau'), findsOneWidget);
      expect(find.text(percentText(600)), findsOneWidget);
      expect(find.text('Renard'), findsOneWidget);
    });

    testWidgets('lead to no sheet, and no longer to all the results', (
      tester,
    ) async {
      // The usual test screen, tall enough to show the duel under the panel.
      tester.view.physicalSize = const Size(800, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpView(
        tester,
        loaded(today(lastClosure: closure), hasResults: true),
      );

      await tester.tap(secondTab);
      await tester.pump();
      await tester.tap(find.text('Moreau'));
      await tester.pumpAndSettle();
      expect(find.textContaining('page /'), findsNothing);
      expect(find.text('Tous les résultats'), findsNothing);
    });

    testWidgets('wait for the first round when it is missing', (tester) async {
      const duelOnly = DayResult(
        day: '2027-01-11',
        winnerId: 'alix',
        rounds: [secondRound],
      );
      final state = HomeLoaded(
        today: today(lastClosure: closure),
        deadline: null,
        live: null,
        latest: duelOnly,
        candidates: candidatesById,
        myDay: null,
      );
      await pumpView(tester, state);

      expect(find.text('Hier soir'), findsOneWidget);
      expect(find.text('Résultats du 1er tour à 18h.'), findsOneWidget);
      expect(find.byTooltip('Partager le 1er tour'), findsNothing);
    });

    testWidgets('are absent before the first closure', (tester) async {
      await pumpView(tester, loaded(today()));

      expect(find.text('Tous les résultats'), findsNothing);
      expect(find.byTooltip('Partager le 1er tour'), findsNothing);
    });

    testWidgets('no list of candidates is offered', (tester) async {
      await pumpView(tester, loaded(today()));

      expect(find.text('Voir les candidats'), findsNothing);
    });

    testWidgets('a second round still to come says when', (tester) async {
      final state = HomeLoaded(
        today: today(lastClosure: const Closure(day: '2027-01-12', round: 1)),
        deadline: null,
        live: null,
        latest: dayWithFirstRound,
        candidates: candidatesById,
        myDay: null,
      );
      await pumpView(tester, state);

      expect(find.text('Résultats du 1er tour'), findsOneWidget);
      expect(find.byType(BarRace), findsOneWidget);
      await tester.tap(secondTab);
      await tester.pump();

      expect(find.text('Résultats du duel à 20h.'), findsOneWidget);
      expect(find.text('Président du jour'), findsNothing);
    });

    testWidgets("tonight's duel is shown first, as the news of the evening", (
      tester,
    ) async {
      await pumpView(
        tester,
        loaded(
          today(
            day: '2027-01-11',
            lastClosure: const Closure(day: '2027-01-11', round: 2),
          ),
          hasResults: true,
        ),
      );

      expect(find.text('Ce soir'), findsOneWidget);
      expect(find.byType(DuelRace), findsOneWidget);
      expect(find.byType(BarRace), findsNothing);
    });

    testWidgets('an older evening of the week goes by its day', (
      tester,
    ) async {
      await pumpView(
        tester,
        loaded(
          today(day: '2027-01-14', lastClosure: closure),
          hasResults: true,
        ),
      );

      expect(find.text('Lundi soir'), findsOneWidget);
      expect(find.byType(BarRace), findsOneWidget);
    });

    testWidgets('an evening more than a week old goes by its date', (
      tester,
    ) async {
      await pumpView(
        tester,
        loaded(
          today(day: '2027-01-20', lastClosure: closure),
          hasResults: true,
        ),
      );

      expect(find.text('Le 11 janvier'), findsOneWidget);
    });

    testWidgets('a candidate missing from the list is skipped', (tester) async {
      final state = HomeLoaded(
        today: today(lastClosure: closure),
        deadline: null,
        live: null,
        latest: closedDay,
        candidates: const {},
        myDay: null,
      );

      await pumpView(tester, state);
      expect(find.byType(BarRace), findsOneWidget);
      expect(find.textContaining('%'), findsNothing);

      await tester.tap(secondTab);
      await tester.pump();
      expect(find.textContaining('%'), findsNothing);
    });

    testWidgets('the blank vote runs in the race, and shows under the duel', (
      tester,
    ) async {
      const blankDay = DayResult(
        day: '2027-01-11',
        winnerId: 'alix',
        rounds: [
          RoundResult(
            round: 1,
            voters: 10,
            blankVotes: 2,
            ranking: [
              Place(candidateId: 'alix', votes: 8, shareTenths: 1000),
            ],
          ),
          RoundResult(
            round: 2,
            voters: 10,
            blankVotes: 1,
            ranking: [
              Place(candidateId: 'alix', votes: 9, shareTenths: 1000),
            ],
          ),
        ],
      );
      final state = HomeLoaded(
        today: today(lastClosure: closure),
        deadline: null,
        live: null,
        latest: blankDay,
        candidates: candidatesById,
        myDay: null,
      );

      await pumpView(tester, state);
      expect(find.text('Vote blanc'), findsOneWidget);
      expect(find.text(percentText(200)), findsOneWidget);
      expect(find.textContaining('Votes blancs'), findsNothing);

      await tester.tap(secondTab);
      await tester.pump();
      expect(find.text(blankText(1, 10)), findsOneWidget);
    });

    testWidgets('no blank vote, no line', (tester) async {
      await pumpView(
        tester,
        loaded(today(lastClosure: closure), hasResults: true),
      );

      expect(find.textContaining('Votes blancs'), findsNothing);
    });

    testWidgets('the replay covers the earlier evenings', (tester) async {
      const earlier = DayResult(
        day: '2027-01-10',
        winnerId: null,
        rounds: [firstRound],
      );
      final state = HomeLoaded(
        today: today(lastClosure: closure),
        deadline: null,
        live: null,
        latest: closedDay,
        candidates: candidatesById,
        myDay: null,
        history: const [earlier, closedDay],
      );

      await pumpView(tester, state);

      final race = tester.widget<BarRace>(find.byType(BarRace));
      expect(race.frames.map((frame) => frame.day), [
        '2027-01-10',
        '2027-01-11',
      ]);
      expect(find.byTooltip('Relancer'), findsOneWidget);
    });
  });

  group('the replay', () {
    test('the replay counts every voter, the blank vote included', () {
      const day = DayResult(
        day: '2027-01-11',
        winnerId: null,
        rounds: [
          RoundResult(
            round: 1,
            voters: 10,
            blankVotes: 2,
            ranking: [
              Place(candidateId: 'alix', votes: 5, shareTenths: 625),
              Place(candidateId: 'basile', votes: 3, shareTenths: 375),
            ],
          ),
        ],
      );

      final frame = raceFrames(const [day], day).single;

      expect(frame.shares, {'alix': 500, 'basile': 300});
      expect(frame.blank, 200);
      expect(frame.votes, {'alix': 5, 'basile': 3});
      expect(frame.blankVotes, 2);
    });

    // Months of evenings, from the launch on 1 December.
    final history = [
      for (var index = 0; index < 150; index++)
        DayResult(
          day: DateTime.utc(
            2026,
            12,
            1 + index,
          ).toIso8601String().substring(0, 10),
          winnerId: 'alix',
          rounds: const [firstRound, secondRound],
        ),
    ];

    test('the race goes back to the launch', () {
      final frames = raceFrames(history, history.last);

      expect(frames, hasLength(150));
      expect(frames.first.day, '2026-12-01');
      expect(frames.last.day, '2027-04-29');
    });

    test('the duel goes back to the launch', () {
      final frames = duelFrames(history, history.last);

      expect(frames, hasLength(150));
      expect(frames.first.day, '2026-12-01');
      expect(frames.last.day, '2027-04-29');
    });

    test('an older evening replays up to itself', () {
      final frames = raceFrames(history, history[99]);

      expect(frames, hasLength(100));
      expect(frames.first.day, '2026-12-01');
      expect(frames.last.day, history[99].day);
    });
  });
}
