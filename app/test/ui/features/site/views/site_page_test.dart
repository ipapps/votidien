import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/data/repositories/results_repository.dart';
import 'package:votidien/data/repositories/today_repository.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/domain/models/today.dart';
import 'package:votidien/ui/core/bar_race.dart';
import 'package:votidien/ui/core/baro_button.dart';
import 'package:votidien/ui/core/countdown.dart';
import 'package:votidien/ui/core/pills.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/features/site/bloc/site_bloc.dart';
import 'package:votidien/ui/features/site/views/site_page.dart';
import 'package:votidien/ui/features/site/views/site_panel.dart';
import 'package:votidien/ui/features/site/views/site_results.dart';

import '../../../../helpers/fixtures.dart';

class MockSiteBloc extends MockBloc<SiteEvent, SiteState> implements SiteBloc {}

void main() {
  late MockSiteBloc bloc;

  const closure = Closure(day: '2027-01-11', round: 2);

  SiteLoaded loaded(
    Today day, {
    DayResult? latest,
    int voters = 12345,
  }) {
    return SiteLoaded(
      today: day,
      deadline: DateTime.now().add(const Duration(hours: 1)),
      live: Live(round: 1, voters: voters),
      latest: latest,
      candidates: candidatesById,
      history: [?latest],
    );
  }

  Future<void> pumpView(WidgetTester tester, SiteState state) async {
    when(() => bloc.state).thenReturn(state);
    await tester.pumpWidget(
      themed(
        BlocProvider<SiteBloc>.value(value: bloc, child: const SiteView()),
      ),
    );
    await tester.pump();
  }

  void wideScreen(WidgetTester tester, {double width = 1280}) {
    tester.view
      ..physicalSize = Size(width, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  setUp(() => bloc = MockSiteBloc());

  testWidgets('the page loads the day on its own', (tester) async {
    final todayRepository = MockTodayRepository();
    final candidateRepository = MockCandidateRepository();
    when(todayRepository.getToday).thenAnswer((_) async => today());
    when(
      candidateRepository.getCandidatesById,
    ).thenAnswer((_) async => candidatesById);

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<TodayRepository>.value(value: todayRepository),
          RepositoryProvider<ResultsRepository>.value(
            value: MockResultsRepository(),
          ),
          RepositoryProvider<CandidateRepository>.value(
            value: candidateRepository,
          ),
        ],
        // Built as the test runs: a constant page may be made while the
        // tests compile, and its constructor then never counts as run.
        child: themed(SitePage(key: UniqueKey())),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byType(SitePanel), findsOneWidget);
    expect(find.text('Vote fermé'), findsOneWidget);
  });

  testWidgets('shows a progress indicator while loading', (tester) async {
    await pumpView(tester, const SiteLoading());

    expect(find.byType(LoadingView), findsOneWidget);
  });

  testWidgets('retries after a failure', (tester) async {
    await pumpView(tester, const SiteFailure());

    await tester.tap(find.text('Réessayer'));

    verify(() => bloc.add(const SiteRefreshed())).called(1);
  });

  testWidgets('asks to reload when the files changed shape', (tester) async {
    await pumpView(tester, const SiteUpdateRequired());

    expect(find.text('Nouvelle version'), findsOneWidget);
    expect(find.text('Rechargez la page pour la voir.'), findsOneWidget);
  });

  testWidgets('each second goes to the screen while it shows', (tester) async {
    await pumpView(tester, const SiteLoading());

    await tester.pump(const Duration(seconds: 2));

    verify(() => bloc.add(const SiteTicked())).called(2);
  });

  testWidgets('coming back to the tab refreshes the day', (tester) async {
    await pumpView(tester, const SiteLoading());

    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);

    verify(() => bloc.add(const SiteRefreshed())).called(1);
  });

  group('the panel', () {
    testWidgets('names the site', (tester) async {
      await pumpView(tester, loaded(today()));

      expect(find.text('Votidien'), findsOneWidget);
      expect(
        find.text('Le baromètre quotidien de la présidentielle'),
        findsOneWidget,
      );
    });

    testWidgets('shows the open round, its voters and the time left, '
        'with no way to vote', (tester) async {
      await pumpView(tester, loaded(today(open: openRound())));

      expect(find.text('1er tour en cours'), findsOneWidget);
      expect(find.byType(LiveDot), findsOneWidget);
      expect(find.text('12 345'), findsOneWidget);
      expect(find.text('votants'), findsOneWidget);
      expect(find.byType(TimeLeft), findsOneWidget);
      expect(find.byType(BaroButton), findsNothing);
      expect(find.text('A voté'), findsNothing);
    });

    testWidgets('counts one voter in the singular', (tester) async {
      await pumpView(tester, loaded(today(open: openRound()), voters: 1));

      expect(find.text('votant'), findsOneWidget);
    });

    testWidgets('shows no time left without a deadline', (tester) async {
      await pumpView(
        tester,
        SiteLoaded(
          today: today(open: openRound(round: 2)),
          deadline: null,
          live: null,
          latest: null,
          candidates: candidatesById,
          history: const [],
        ),
      );

      expect(find.text('2nd tour en cours'), findsOneWidget);
      expect(find.text('0'), findsOneWidget);
      expect(find.byType(TimeLeft), findsNothing);
    });

    testWidgets('says when the vote opens', (tester) async {
      await pumpView(tester, loaded(today()));

      expect(find.text('Vote fermé'), findsOneWidget);
      expect(find.text('Ouverture à 08:00.'), findsOneWidget);
    });

    testWidgets('sends to tomorrow once the day is over', (tester) async {
      final day = today(
        lastClosure: const Closure(day: '2027-01-12', round: 2),
      );
      await pumpView(tester, loaded(day));

      expect(find.text('Prochain vote demain à 08:00.'), findsOneWidget);
    });

    testWidgets('says when the vote is paused', (tester) async {
      await pumpView(tester, loaded(today(status: AppStatus.paused)));

      expect(find.text('Vote suspendu'), findsOneWidget);
      expect(find.text('Le vote reprendra dès que possible.'), findsOneWidget);
    });

    testWidgets('says when the barometer is over', (tester) async {
      await pumpView(tester, loaded(today(status: AppStatus.finished)));

      expect(find.text('Baromètre terminé'), findsOneWidget);
    });
  });

  group('the results', () {
    testWidgets('show the replay of the first round first', (tester) async {
      await pumpView(
        tester,
        loaded(today(lastClosure: closure), latest: closedDay),
      );

      expect(find.byType(BarRace), findsOneWidget);
      expect(find.text('Tous les résultats'), findsNothing);
    });

    testWidgets('show the duel and the president of the day', (tester) async {
      await pumpView(
        tester,
        loaded(today(lastClosure: closure), latest: closedDay),
      );

      await tester.tap(find.text('2nd tour'));
      await tester.pump();

      expect(find.text('lundi 11 janvier'), findsOneWidget);
      expect(find.text(alix.elected), findsOneWidget);
      expect(find.text('Moreau'), findsOneWidget);
      expect(find.text('60,0 %'), findsOneWidget);
      expect(find.text('40,0 %'), findsOneWidget);
      expect(find.textContaining('Votes blancs'), findsNothing);
    });

    testWidgets('give the blank votes of the duel', (tester) async {
      const withBlank = DayResult(
        day: '2027-01-11',
        winnerId: 'alix',
        rounds: [
          firstRound,
          RoundResult(
            round: 2,
            voters: 10,
            blankVotes: 1,
            ranking: [
              Place(candidateId: 'alix', votes: 6, shareTenths: 667),
              Place(candidateId: 'basile', votes: 3, shareTenths: 333),
            ],
          ),
        ],
      );
      await pumpView(
        tester,
        loaded(today(lastClosure: closure), latest: withBlank),
      );

      await tester.tap(find.text('2nd tour'));
      await tester.pump();

      expect(find.textContaining('Votes blancs'), findsOneWidget);
    });

    testWidgets('wait for the duel before 20:00', (tester) async {
      final day = today(
        lastClosure: const Closure(day: '2027-01-12', round: 1),
      );
      await pumpView(tester, loaded(day, latest: dayWithFirstRound));

      expect(find.text('Résultats du 1er tour'), findsOneWidget);
      await tester.tap(find.text('2nd tour'));
      await tester.pump();

      expect(find.text('Résultats du duel à 20h.'), findsOneWidget);
    });

    testWidgets('wait for the first round when it is missing', (tester) async {
      const duelOnly = DayResult(
        day: '2027-01-11',
        winnerId: 'alix',
        rounds: [secondRound],
      );
      await pumpView(
        tester,
        loaded(today(lastClosure: closure), latest: duelOnly),
      );

      expect(find.text('Hier soir'), findsOneWidget);
      expect(find.text('Résultats du 1er tour à 18h.'), findsOneWidget);
    });

    testWidgets('are not shown before the first closure', (tester) async {
      await pumpView(tester, loaded(today(), latest: closedDay));

      expect(find.byType(SiteResults), findsNothing);
    });

    testWidgets('are hidden during the silence, as in the app', (
      tester,
    ) async {
      final day = today(status: AppStatus.silence, lastClosure: closure);
      await pumpView(tester, loaded(day, latest: closedDay));

      expect(find.text('Silence'), findsOneWidget);
      expect(find.byType(SiteResults), findsNothing);
    });
  });

  group('on a wide screen', () {
    testWidgets('puts the results beside the panel', (tester) async {
      wideScreen(tester);
      await pumpView(
        tester,
        loaded(today(lastClosure: closure), latest: closedDay),
      );

      final panel = tester.getRect(find.byType(SitePanel));
      final results = tester.getRect(find.byType(SiteResults));
      expect(results.left, greaterThan(panel.right));
      expect(results.top, lessThan(panel.bottom));
    });

    testWidgets('starts at 900 pixels wide', (tester) async {
      wideScreen(tester, width: 900);
      await pumpView(
        tester,
        loaded(today(lastClosure: closure), latest: closedDay),
      );

      final panel = tester.getRect(find.byType(SitePanel));
      final results = tester.getRect(find.byType(SiteResults));
      expect(results.left, greaterThan(panel.right));
    });

    testWidgets('leaves the right side empty during the silence', (
      tester,
    ) async {
      wideScreen(tester);
      final day = today(status: AppStatus.silence, lastClosure: closure);
      await pumpView(tester, loaded(day, latest: closedDay));

      expect(find.byType(SiteResults), findsNothing);
      expect(find.byType(SitePanel), findsOneWidget);
    });
  });
}
