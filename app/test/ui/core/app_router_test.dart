import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/data/repositories/reminder_repository.dart';
import 'package:votidien/data/repositories/results_repository.dart';
import 'package:votidien/data/repositories/session_repository.dart';
import 'package:votidien/data/repositories/today_repository.dart';
import 'package:votidien/data/repositories/vote_repository.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/sign_in_provider.dart';
import 'package:votidien/ui/core/app_router.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/features/about/views/about_page.dart';
import 'package:votidien/ui/features/candidates/views/candidate_page.dart';
import 'package:votidien/ui/features/candidates/views/candidates_page.dart';
import 'package:votidien/ui/features/history/views/history_page.dart';
import 'package:votidien/ui/features/home/views/home_page.dart';
import 'package:votidien/ui/features/results/views/results_page.dart';
import 'package:votidien/ui/features/sign_in/views/sign_in_page.dart';
import 'package:votidien/ui/features/trends/views/trends_page.dart';
import 'package:votidien/ui/features/vote/views/vote_page.dart';

import '../../helpers/fixtures.dart';

void main() {
  late GoRouter router;

  Future<void> pumpApp(WidgetTester tester) async {
    final todayRepository = MockTodayRepository();
    final results = MockResultsRepository();
    final candidates = MockCandidateRepository();
    final votes = MockVoteRepository();
    final session = MockSessionRepository();
    when(todayRepository.getToday).thenAnswer((_) async => today());
    when(results.getHistory).thenAnswer((_) async => const []);
    when(results.getShifts).thenThrow(const ContentUnavailable());
    when(() => results.getDay(any())).thenThrow(const ContentUnavailable());
    when(candidates.getCandidates).thenAnswer((_) async => [alix]);
    when(
      candidates.getCandidatesById,
    ).thenAnswer((_) async => candidatesById);
    when(votes.getMyDay).thenAnswer((_) async => null);
    when(() => session.providers).thenReturn(const [SignInProvider.google]);
    final reminders = MockReminderRepository();
    when(() => reminders.sync(any())).thenAnswer((_) async {});
    when(() => reminders.syncRenewal(any())).thenAnswer((_) async {});
    when(reminders.isEnabled).thenAnswer((_) async => false);

    router = buildRouter();
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<TodayRepository>.value(value: todayRepository),
          RepositoryProvider<ResultsRepository>.value(value: results),
          RepositoryProvider<CandidateRepository>.value(value: candidates),
          RepositoryProvider<VoteRepository>.value(value: votes),
          RepositoryProvider<SessionRepository>.value(value: session),
          RepositoryProvider<ReminderRepository>.value(value: reminders),
        ],
        child: MaterialApp.router(theme: buildTheme(), routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('opens on the day', (tester) async {
    await pumpApp(tester);

    expect(find.byType(HomePage), findsOneWidget);
  });

  testWidgets('the tabs lead to their screens', (tester) async {
    await pumpApp(tester);

    expect(find.text('Historique'), findsNothing);

    await tester.tap(find.text('Candidats'));
    await tester.pumpAndSettle();
    expect(find.byType(CandidatesPage), findsOneWidget);

    await tester.tap(find.text('Tendances'));
    await tester.pumpAndSettle();
    expect(find.byType(TrendsPage), findsOneWidget);

    await tester.tap(find.text('À propos'));
    await tester.pumpAndSettle();
    expect(find.byType(AboutPage), findsOneWidget);

    await tester.tap(find.text('Direct'));
    await tester.pumpAndSettle();
    expect(find.byType(HomePage), findsOneWidget);
  });

  testWidgets('a tab left and come back to shows at once', (tester) async {
    await pumpApp(tester);
    expect(find.byType(HomeView), findsOneWidget);

    await tester.tap(find.text('Tendances'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Direct'));
    await tester.pump();

    expect(find.byType(LoadingView), findsNothing);
    expect(find.byType(HomeView), findsOneWidget);
    await tester.pumpAndSettle();
  });

  testWidgets('every other address has its screen', (tester) async {
    await pumpApp(tester);

    final addresses = <String, Type>{
      // Out of the tabs for now, but still there.
      '/historique': HistoryPage,
      '/vote': VotePage,
      '/connexion': SignInPage,
      '/resultats/2027-01-11': ResultsPage,
    };
    for (final MapEntry(key: address, value: page) in addresses.entries) {
      router.go(address);
      await tester.pumpAndSettle();

      expect(find.byType(page), findsOneWidget, reason: address);
    }
  });

  testWidgets('an address passes its value to the screen', (tester) async {
    await pumpApp(tester);

    router.go('/resultats/2027-01-11');
    await tester.pumpAndSettle();
    final results = tester.widget<ResultsPage>(find.byType(ResultsPage));
    expect(results.day, '2027-01-11');
  });

  testWidgets("a candidate's sheet opens under the tab bar", (tester) async {
    await pumpApp(tester);

    await tester.tap(find.text('Candidats'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alix Moreau'));
    await tester.pumpAndSettle();

    final sheet = tester.widget<CandidatePage>(find.byType(CandidatePage));
    expect(sheet.id, 'alix');
    expect(find.text('Direct'), findsOneWidget);

    await tester.tap(find.byTooltip('Retour').first);
    await tester.pumpAndSettle();
    expect(find.byType(CandidatePage), findsNothing);
    expect(find.byType(CandidatesPage), findsOneWidget);
  });

  testWidgets('the update screen leaves no way around it', (tester) async {
    await pumpApp(tester);

    router.go('/mise-a-jour');
    await tester.pumpAndSettle();

    expect(find.text('Mise à jour nécessaire'), findsOneWidget);
    expect(find.text('Direct'), findsNothing);
  });

  testWidgets('the tab of the current screen is selected', (tester) async {
    await pumpApp(tester);

    final direct = tester.getSemantics(find.text('Direct'));
    final trends = tester.getSemantics(find.text('Tendances'));

    expect(
      direct.getSemanticsData().flagsCollection.isSelected.toString(),
      contains('isTrue'),
    );
    expect(
      trends.getSemanticsData().flagsCollection.isSelected.toString(),
      contains('isFalse'),
    );
  });
}
