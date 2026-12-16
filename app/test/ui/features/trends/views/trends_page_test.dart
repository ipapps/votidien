import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/data/repositories/results_repository.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/shifts.dart';
import 'package:votidien/domain/models/trends.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/features/trends/bloc/trends_bloc.dart';
import 'package:votidien/ui/features/trends/views/trends_page.dart';

import '../../../../helpers/fixtures.dart';

class MockTrendsBloc extends MockBloc<TrendsEvent, TrendsState>
    implements TrendsBloc {}

const noShifts = Shifts(day: null, daily: [], transfers: [], loyalty: []);

const fullTrends = Trends(
  days: 12,
  evenings: 10,
  wins: [
    Tally(candidateId: 'alix', count: 7),
    Tally(candidateId: 'basile', count: 3),
  ],
  currentStreak: Streak(
    candidateId: 'basile',
    evenings: 2,
    lastDay: '2027-01-12',
  ),
  recordStreak: Streak(candidateId: 'alix', evenings: 5, lastDay: '2027-01-08'),
  duels: [
    Tally(candidateId: 'alix', count: 10),
    Tally(candidateId: 'basile', count: 1),
  ],
  week: WeekMoves(
    fromDay: '2027-01-05',
    fromVoters: 980,
    toDay: '2027-01-12',
    toVoters: 1240,
    rise: ShareMove(candidateId: 'camille', fromTenths: 301, toTenths: 343),
    fall: ShareMove(candidateId: 'alix', fromTenths: 250, toTenths: 198),
  ),
  turnout: Turnout(
    latestDay: '2027-01-12',
    latestVoters: 1240,
    recordDay: '2027-01-09',
    recordVoters: 1512,
  ),
  turnover: Turnover(changed: 124, voters: 1000, shareTenths: 124),
  gainer: Balance(candidateId: 'basile', arrived: 52, left: 18),
  loser: Balance(candidateId: 'alix', arrived: 3, left: 24),
  shifts: shiftsOfDay,
);

/// One closed day, and nothing to say about it yet.
const emptyTrends = Trends(
  days: 1,
  evenings: 0,
  wins: [],
  currentStreak: null,
  recordStreak: null,
  duels: [],
  week: null,
  turnout: null,
  turnover: null,
  gainer: null,
  loser: null,
  shifts: noShifts,
);

Trends leadersOf(List<Tally> wins) {
  return Trends(
    days: 2,
    evenings: 2,
    wins: wins,
    currentStreak: null,
    recordStreak: null,
    duels: const [],
    week: null,
    turnout: null,
    turnover: null,
    gainer: null,
    loser: null,
    shifts: noShifts,
  );
}

void main() {
  late MockTrendsBloc bloc;

  Future<void> pumpView(
    WidgetTester tester,
    TrendsState state,
  ) async {
    tester.view.physicalSize = const Size(1000, 12000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    when(() => bloc.state).thenReturn(state);
    await tester.pumpWidget(
      themed(
        BlocProvider<TrendsBloc>.value(value: bloc, child: const TrendsView()),
      ),
    );
  }

  TrendsLoaded loaded(
    Trends trends, {
    FlowMeasure measure = FlowMeasure.daily,
    Map<String, Candidate>? candidates,
  }) {
    return TrendsLoaded(
      trends: trends,
      candidates: candidates ?? candidatesById,
      measure: measure,
    );
  }

  setUp(() => bloc = MockTrendsBloc());

  testWidgets('the page loads the trends', (tester) async {
    final resultsRepository = MockResultsRepository();
    final candidateRepository = MockCandidateRepository();
    when(
      resultsRepository.getHistory,
    ).thenAnswer((_) async => const [closedDay]);
    when(resultsRepository.getShifts).thenAnswer((_) async => shiftsOfDay);
    when(
      candidateRepository.getCandidatesById,
    ).thenAnswer((_) async => candidatesById);

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<ResultsRepository>.value(
            value: resultsRepository,
          ),
          RepositoryProvider<CandidateRepository>.value(
            value: candidateRepository,
          ),
        ],
        child: themed(const TrendsPage()),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Le plus élu'), findsOneWidget);
  });

  testWidgets('shows a progress indicator while loading', (tester) async {
    await pumpView(tester, const TrendsLoading());

    expect(find.byType(LoadingView), findsOneWidget);
  });

  testWidgets('a tab of its own has no back button', (tester) async {
    await pumpView(tester, const TrendsLoading());

    expect(find.text('Tendances'), findsOneWidget);
    expect(find.byTooltip('Retour'), findsNothing);
  });

  testWidgets('retries after a failure', (tester) async {
    await pumpView(tester, const TrendsFailure());

    await tester.tap(find.text('Réessayer'));

    verify(() => bloc.add(const TrendsRequested())).called(1);
  });

  testWidgets('coming back to the app refreshes the trends', (tester) async {
    await pumpView(tester, const TrendsLoading());

    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);

    verify(() => bloc.add(const TrendsRequested())).called(1);
  });

  testWidgets('waits for a first closed round', (tester) async {
    const nothing = Trends(
      days: 0,
      evenings: 0,
      wins: [],
      currentStreak: null,
      recordStreak: null,
      duels: [],
      week: null,
      turnout: null,
      turnover: null,
      gainer: null,
      loser: null,
      shifts: noShifts,
    );

    await pumpView(tester, loaded(nothing));

    expect(find.text('Pas encore de résultats'), findsOneWidget);
  });

  testWidgets('the leader comes first, with the evenings won', (tester) async {
    await pumpView(tester, loaded(fullTrends));

    expect(find.text('Le plus élu'), findsOneWidget);
    expect(
      find.text('${countText(7, 'soirée', 'soirées')} gagnées sur 10'),
      findsOneWidget,
    );
    expect(find.textContaining('sondage'), findsNothing);
  });

  testWidgets('the record shows the evenings, the runs and the duels', (
    tester,
  ) async {
    await pumpView(tester, loaded(fullTrends));

    expect(find.text('soirées gagnées sur 10'), findsNWidgets(2));
    expect(find.text('7'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('soirées, série en cours'), findsOneWidget);
    expect(find.text("soirées, record jusqu'au 8 janvier"), findsOneWidget);
    expect(find.text('duels disputés sur 10 soirées'), findsOneWidget);
    expect(find.text('duel disputé sur 10 soirées'), findsOneWidget);
  });

  testWidgets('a record still running is said once', (tester) async {
    const run = Streak(candidateId: 'alix', evenings: 1, lastDay: '2027-01-12');
    const trends = Trends(
      days: 1,
      evenings: 1,
      wins: [Tally(candidateId: 'alix', count: 1)],
      currentStreak: run,
      recordStreak: run,
      duels: [],
      week: null,
      turnout: null,
      turnover: null,
      gainer: null,
      loser: null,
      shifts: noShifts,
    );

    await pumpView(tester, loaded(trends));

    expect(find.text('soirée, record en cours'), findsOneWidget);
    expect(find.text('soirée gagnée sur 1'), findsOneWidget);
  });

  testWidgets('the week shows its two rounds, its rise and its fall', (
    tester,
  ) async {
    await pumpView(tester, loaded(fullTrends));

    expect(
      find.text(
        'Le 1er tour du mardi 12 janvier, ${votersText(1240)}, comparé à '
        'celui du mardi 5 janvier, ${votersText(980)}.',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Plus forte hausse, de ${percentText(301)} à ${percentText(343)}',
      ),
      findsOneWidget,
    );
    expect(find.text(signedPointsText(42)), findsOneWidget);
    expect(find.text(signedPointsText(-52)), findsOneWidget);
    expect(find.text('Votants du samedi 9 janvier'), findsOneWidget);
    expect(find.text(thousandsText(1512)), findsOneWidget);
  });

  testWidgets('the movements count voters, never one person', (tester) async {
    await pumpView(tester, loaded(fullTrends));

    expect(
      find.text('124 sur ${votersText(1000)}, depuis leur dernier vote'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Votants : ${countText(52, 'arrivé', 'arrivés')}, '
        '${countText(18, 'parti', 'partis')}',
      ),
      findsOneWidget,
    );
    expect(find.text(signedText(34)), findsOneWidget);
    expect(find.text(signedText(-21)), findsOneWidget);
    expect(find.text('Alix Moreau vers Basile Renard'), findsOneWidget);
  });

  testWidgets('a woman leads as « la plus élue »', (tester) async {
    await pumpView(
      tester,
      loaded(leadersOf(const [Tally(candidateId: 'camille', count: 2)])),
    );

    expect(find.text('La plus élue'), findsOneWidget);
  });

  testWidgets('tied leaders are all named', (tester) async {
    await pumpView(
      tester,
      loaded(
        leadersOf(const [
          Tally(candidateId: 'alix', count: 1),
          Tally(candidateId: 'basile', count: 1),
        ]),
      ),
    );

    expect(find.text('Les plus élus'), findsOneWidget);
    expect(find.text('Alix Moreau et Basile Renard'), findsOneWidget);
    expect(
      find.text('${countText(1, 'soirée gagnée', '')} sur 2, à égalité'),
      findsOneWidget,
    );
  });

  testWidgets('tied women lead as « les plus élues »', (tester) async {
    final dora = candidate('dora', name: 'Dora Lemoine', sex: Sex.female);

    await pumpView(
      tester,
      loaded(
        leadersOf(const [
          Tally(candidateId: 'camille', count: 1),
          Tally(candidateId: 'dora', count: 1),
        ]),
        candidates: {...candidatesById, dora.id: dora},
      ),
    );

    expect(find.text('Les plus élues'), findsOneWidget);
  });

  testWidgets('every empty indicator says what it waits for', (tester) async {
    await pumpView(tester, loaded(emptyTrends));

    expect(find.text('Pas encore de soirée close.'), findsOneWidget);
    expect(find.text('Pas encore de vainqueur.'), findsOneWidget);
    expect(find.text('Pas encore de série.'), findsOneWidget);
    expect(find.text('Pas encore de duel.'), findsOneWidget);
    expect(find.text('Il faut une semaine de résultats.'), findsOneWidget);
    expect(find.text('Pas encore de 1er tour.'), findsOneWidget);
    expect(find.text('Pas encore de mouvement.'), findsNWidgets(2));
    expect(
      find.text('Pas encore assez de votes pour cette mesure.'),
      findsOneWidget,
    );
  });

  testWidgets('a still week has neither rise nor fall', (tester) async {
    const still = Trends(
      days: 8,
      evenings: 0,
      wins: [],
      currentStreak: null,
      recordStreak: null,
      duels: [],
      week: WeekMoves(
        fromDay: '2027-01-05',
        fromVoters: 10,
        toDay: '2027-01-12',
        toVoters: 10,
        rise: null,
        fall: null,
      ),
      turnout: null,
      turnover: null,
      gainer: null,
      loser: null,
      shifts: noShifts,
    );

    await pumpView(tester, loaded(still));

    expect(find.text('Aucune hausse sur la semaine.'), findsOneWidget);
    expect(find.text('Aucune baisse sur la semaine.'), findsOneWidget);
  });

  testWidgets('a candidate missing from the list is skipped', (tester) async {
    await pumpView(tester, loaded(fullTrends, candidates: const {}));

    expect(find.text('Pas encore de soirée close.'), findsOneWidget);
    expect(find.text('Pas encore de vainqueur.'), findsOneWidget);
    expect(find.text('Pas encore de série.'), findsOneWidget);
    expect(find.text('Aucune hausse sur la semaine.'), findsOneWidget);
    expect(find.text('Pas encore de mouvement.'), findsOneWidget);
    expect(find.textContaining('vers'), findsNothing);
  });

  testWidgets('a measure can be chosen', (tester) async {
    await pumpView(tester, loaded(fullTrends));

    await tester.tap(find.text('Fidélité'));

    verify(
      () => bloc.add(const TrendsMeasureSelected(FlowMeasure.loyalty)),
    ).called(1);
  });

  testWidgets('the transfers show their own flows', (tester) async {
    await pumpView(
      tester,
      loaded(fullTrends, measure: FlowMeasure.transfers),
    );

    expect(find.text('Camille Aubert vers Alix Moreau'), findsOneWidget);
  });

  testWidgets('the loyalty shows the loyal voters', (tester) async {
    await pumpView(tester, loaded(fullTrends, measure: FlowMeasure.loyalty));

    expect(find.text('30 sur ${votersText(40)}'), findsOneWidget);
    expect(find.text(percentText(750)), findsOneWidget);
  });

  testWidgets('voters who stayed are named so', (tester) async {
    const stayed = Trends(
      days: 1,
      evenings: 0,
      wins: [],
      currentStreak: null,
      recordStreak: null,
      duels: [],
      week: null,
      turnout: null,
      turnover: null,
      gainer: null,
      loser: null,
      shifts: Shifts(
        day: null,
        daily: [
          VoterFlow(
            fromId: 'basile',
            toId: 'basile',
            voters: 40,
            shareTenths: 800,
          ),
        ],
        transfers: [],
        loyalty: [],
      ),
    );

    await pumpView(tester, loaded(stayed));

    expect(find.text('Basile Renard, sans changement'), findsOneWidget);
  });
}
