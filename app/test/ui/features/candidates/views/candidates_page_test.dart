import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/ui/core/candidate_row.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/features/candidates/bloc/candidates_bloc.dart';
import 'package:votidien/ui/features/candidates/views/candidates_page.dart';

import '../../../../helpers/fixtures.dart';
import '../../../../helpers/routed.dart';

class MockCandidatesBloc extends MockBloc<CandidatesEvent, CandidatesState>
    implements CandidatesBloc {}

void main() {
  late MockCandidatesBloc bloc;

  Future<void> pumpView(WidgetTester tester, CandidatesState state) async {
    when(() => bloc.state).thenReturn(state);
    await tester.pumpWidget(
      routed(
        BlocProvider<CandidatesBloc>.value(
          value: bloc,
          child: const CandidatesView(),
        ),
      ),
    );
    await tester.pump();
  }

  setUp(() => bloc = MockCandidatesBloc());

  testWidgets('the page loads the list on its own', (tester) async {
    final candidateRepository = MockCandidateRepository();
    when(
      candidateRepository.getCandidates,
    ).thenAnswer((_) async => [basile, alix]);

    await tester.pumpWidget(
      RepositoryProvider<CandidateRepository>.value(
        value: candidateRepository,
        child: routed(const CandidatesPage()),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Alix Moreau'), findsOneWidget);
    expect(find.text('Basile Renard'), findsOneWidget);
  });

  testWidgets('shows a progress indicator while loading', (tester) async {
    await pumpView(tester, const CandidatesLoading());

    expect(find.byType(LoadingView), findsOneWidget);
    expect(find.text('Candidats'), findsOneWidget);
  });

  testWidgets('retries after a failure', (tester) async {
    await pumpView(tester, const CandidatesFailure());

    await tester.tap(find.text('Réessayer'));

    verify(() => bloc.add(const CandidatesRequested())).called(1);
  });

  testWidgets('coming back to the app refreshes the list', (tester) async {
    await pumpView(tester, const CandidatesLoading());

    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);

    verify(() => bloc.add(const CandidatesRequested())).called(1);
  });

  testWidgets('says so before the list is published', (tester) async {
    await pumpView(tester, const CandidatesLoaded([]));

    expect(find.text('Pas encore de candidats'), findsOneWidget);
  });

  testWidgets('a directory, in its order, with no score', (tester) async {
    await pumpView(tester, CandidatesLoaded([camille, alix, basile]));

    expect(find.text('Par ordre alphabétique'), findsOneWidget);
    final rows = tester.widgetList<CandidateRow>(find.byType(CandidateRow));
    expect(rows.map((row) => row.candidate), [camille, alix, basile]);
    expect(find.text('Parti alix'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
  });

  testWidgets('a tab of its own has no back button', (tester) async {
    await pumpView(tester, const CandidatesLoading());

    expect(find.byTooltip('Retour'), findsNothing);
    expect(find.byIcon(Icons.arrow_back), findsNothing);
  });

  testWidgets('a candidate leads to their sheet', (tester) async {
    await pumpView(tester, CandidatesLoaded([alix, basile]));

    await tester.tap(find.text('Basile Renard'));
    await tester.pumpAndSettle();

    expect(find.text('page /candidats/basile'), findsOneWidget);
  });
}
