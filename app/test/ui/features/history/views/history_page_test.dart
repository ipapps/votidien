import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/data/repositories/results_repository.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/share_chart.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/features/history/bloc/history_bloc.dart';
import 'package:votidien/ui/features/history/views/history_page.dart';

import '../../../../helpers/fixtures.dart';
import '../../../../helpers/routed.dart';

class MockHistoryBloc extends MockBloc<HistoryEvent, HistoryState>
    implements HistoryBloc {}

void main() {
  late MockHistoryBloc bloc;

  Future<void> pumpView(WidgetTester tester, HistoryState state) async {
    when(() => bloc.state).thenReturn(state);
    await tester.pumpWidget(
      routed(
        BlocProvider<HistoryBloc>.value(
          value: bloc,
          child: const HistoryView(),
        ),
      ),
    );
    await tester.pump();
  }

  setUp(() => bloc = MockHistoryBloc());

  testWidgets('the page loads the history', (tester) async {
    final resultsRepository = MockResultsRepository();
    final candidateRepository = MockCandidateRepository();
    when(
      resultsRepository.getHistory,
    ).thenAnswer((_) async => const [closedDay]);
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
        child: routed(const HistoryPage()),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byType(ShareChart), findsOneWidget);
  });

  testWidgets('shows a progress indicator while loading', (tester) async {
    await pumpView(tester, const HistoryLoading());

    expect(find.byType(LoadingView), findsOneWidget);
  });

  testWidgets('a tab of its own has no back button', (tester) async {
    await pumpView(tester, const HistoryLoading());

    expect(find.text('Historique'), findsOneWidget);
    expect(find.byTooltip('Retour'), findsNothing);
  });

  testWidgets('retries after a failure', (tester) async {
    await pumpView(tester, const HistoryFailure());

    await tester.tap(find.text('Réessayer'));

    verify(() => bloc.add(const HistoryRequested())).called(1);
  });

  testWidgets('says when there is nothing yet', (tester) async {
    await pumpView(
      tester,
      HistoryLoaded(days: const [], candidates: candidatesById),
    );

    expect(find.text('Pas encore de résultats'), findsOneWidget);
  });

  testWidgets('shows the graph and the legend, without a warning', (
    tester,
  ) async {
    await pumpView(
      tester,
      HistoryLoaded(days: const [closedDay], candidates: candidatesById),
    );

    expect(find.byType(ShareChart), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(ChartLegend),
        matching: find.text('Alix Moreau'),
      ),
      findsOneWidget,
    );
    expect(find.textContaining('sondage'), findsNothing);
  });

  testWidgets('lists the winners, latest first', (tester) async {
    const older = DayResult(
      day: '2027-01-10',
      winnerId: 'basile',
      rounds: [secondRound],
    );
    await pumpView(
      tester,
      HistoryLoaded(days: const [older, closedDay], candidates: candidatesById),
    );

    final latest = tester.getTopLeft(find.text('lundi 11 janvier'));
    final previous = tester.getTopLeft(find.text('dimanche 10 janvier'));
    expect(latest.dy, lessThan(previous.dy));
    expect(find.text(percentText(600)), findsNWidgets(2));
  });

  testWidgets('a day still running has no winner yet', (tester) async {
    await pumpView(
      tester,
      HistoryLoaded(
        days: const [dayWithFirstRound],
        candidates: candidatesById,
      ),
    );

    expect(find.text('Pas encore de vainqueur'), findsOneWidget);
    expect(find.text(percentText(600)), findsNothing);
  });

  testWidgets('a day opens its results', (tester) async {
    await pumpView(
      tester,
      HistoryLoaded(days: const [closedDay], candidates: candidatesById),
    );

    await tester.tap(find.text('lundi 11 janvier'));
    await tester.pumpAndSettle();

    expect(find.text('page /resultats/2027-01-11'), findsOneWidget);
  });
}
