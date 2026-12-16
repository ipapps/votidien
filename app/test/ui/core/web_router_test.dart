import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/data/repositories/results_repository.dart';
import 'package:votidien/data/repositories/today_repository.dart';
import 'package:votidien/data/repositories/web_session_repository.dart';
import 'package:votidien/data/repositories/web_vote_repository.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/today.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/core/web_router.dart';
import 'package:votidien/ui/features/site/views/voting_site_page.dart';
import 'package:votidien/ui/features/vote/views/web_vote_page.dart';
import 'package:votidien/ui/features/web_sign_in/views/web_sign_in_page.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/still_animations.dart';

void main() {
  late GoRouter router;

  Future<void> pumpSite(WidgetTester tester) async {
    final todayRepository = MockTodayRepository();
    final candidates = MockCandidateRepository();
    final votes = MockWebVoteRepository();
    final session = MockWebSessionRepository();
    when(
      todayRepository.getToday,
    ).thenAnswer((_) async => today(open: openRound()));
    when(
      todayRepository.getLive,
    ).thenAnswer((_) async => const Live(round: 1, voters: 12));
    when(candidates.getCandidates).thenAnswer((_) async => [alix]);
    when(
      candidates.getCandidatesById,
    ).thenAnswer((_) async => candidatesById);
    when(votes.getMyDay).thenAnswer((_) async => null);
    when(session.prepare).thenThrow(const SignInFailed());
    when(
      () => session.erasurePage,
    ).thenReturn(Uri.parse('http://localhost:3000/suppression'));

    router = buildWebRouter();
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<TodayRepository>.value(value: todayRepository),
          RepositoryProvider<ResultsRepository>.value(
            value: MockResultsRepository(),
          ),
          RepositoryProvider<CandidateRepository>.value(value: candidates),
          RepositoryProvider<WebVoteRepository>.value(value: votes),
          RepositoryProvider<WebSessionRepository>.value(value: session),
        ],
        child: MaterialApp.router(
          theme: buildTheme(),
          builder: stillAnimations,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('opens on the day, then on the ballot', (tester) async {
    await pumpSite(tester);
    expect(find.byType(VotingSitePage), findsOneWidget);

    await tester.tap(find.text('Voter au 1er tour'));
    await tester.pumpAndSettle();

    expect(find.byType(WebVotePage), findsOneWidget);
  });

  testWidgets('a screen opened by its address still has a way back', (
    tester,
  ) async {
    await pumpSite(tester);
    for (final (address, page) in [
      ('/vote', WebVotePage),
      ('/connexion', WebSignInPage),
    ]) {
      router.go(address);
      await tester.pumpAndSettle();
      expect(find.byType(page), findsOneWidget);

      await tester.tap(find.byTooltip('Retour'));
      await tester.pumpAndSettle();
      expect(find.byType(VotingSitePage), findsOneWidget);
    }
  });

  testWidgets('an unknown address leads to the day', (tester) async {
    await pumpSite(tester);

    router.go('/nulle-part');
    await tester.pumpAndSettle();

    expect(find.byType(VotingSitePage), findsOneWidget);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/');
  });
}
