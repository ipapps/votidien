import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/data/repositories/today_repository.dart';
import 'package:votidien/data/repositories/web_vote_repository.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/ballot_choice.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/core/web_closed_view.dart';
import 'package:votidien/ui/features/vote/views/voted_view.dart';
import 'package:votidien/ui/features/vote/views/web_vote_page.dart';

import '../../../../helpers/fixtures.dart';
import '../../../../helpers/routed.dart';

void main() {
  late MockWebVoteRepository votes;

  Future<void> pumpPage(WidgetTester tester) async {
    final todayRepository = MockTodayRepository();
    final candidates = MockCandidateRepository();
    when(
      todayRepository.getToday,
    ).thenAnswer((_) async => today(open: openRound()));
    when(candidates.getCandidates).thenAnswer((_) async => [alix, basile]);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<TodayRepository>.value(value: todayRepository),
          RepositoryProvider<CandidateRepository>.value(value: candidates),
          RepositoryProvider<WebVoteRepository>.value(value: votes),
        ],
        child: routed(const WebVotePage()),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  setUp(() {
    votes = MockWebVoteRepository();
    when(votes.getMyDay).thenAnswer((_) async => null);
  });

  testWidgets('votes as in the app, without renewal nor reminder', (
    tester,
  ) async {
    when(
      () => votes.vote(
        day: '2027-01-12',
        round: 1,
        choice: const CandidateChoice('alix'),
        renew: false,
      ),
    ).thenAnswer((_) async {});
    await pumpPage(tester);

    expect(find.byType(Switch), findsNothing);
    await tester.tap(find.text(alix.party));
    await tester.pump();
    await tester.tap(find.text('Voter'));
    await tester.pump();
    await tester.pump();

    expect(find.byType(VotedView), findsOneWidget);
    expect(find.textContaining('reconduit'), findsNothing);
    expect(find.text('Me prévenir à chaque rendez-vous'), findsNothing);
  });

  testWidgets('sends to the app when the website is closed', (tester) async {
    when(votes.getMyDay).thenThrow(const WebVoteClosed());
    await pumpPage(tester);

    expect(find.byType(WebClosedView), findsOneWidget);
  });

  testWidgets('keeps one column on a wide screen, blue to the edges', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1280, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      themed(
        VotedView(
          closesAt: '18:00',
          renewing: false,
          extendsRenewal: false,
          offersReminders: false,
          onReminders: () {},
        ),
      ),
    );

    expect(tester.getSize(find.byType(VotedView)).width, 1280);
    expect(
      tester.getSize(find.byType(FilledButton)).width,
      lessThanOrEqualTo(pageMaxWidth),
    );
  });
}
