import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/data/repositories/results_repository.dart';
import 'package:votidien/data/repositories/today_repository.dart';
import 'package:votidien/data/repositories/web_vote_repository.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/today.dart';
import 'package:votidien/ui/core/ceremony_parts.dart';
import 'package:votidien/ui/core/web_closed_view.dart';
import 'package:votidien/ui/features/site/views/voting_site_page.dart';

import '../../../../helpers/fake_link_launcher.dart';
import '../../../../helpers/fixtures.dart';
import '../../../../helpers/routed.dart';

void main() {
  late MockWebVoteRepository votes;
  late List<bool> told;

  Future<void> pumpPage(WidgetTester tester, {bool open = true}) async {
    final todayRepository = MockTodayRepository();
    final candidates = MockCandidateRepository();
    when(
      todayRepository.getToday,
    ).thenAnswer((_) async => today(open: open ? openRound() : null));
    when(
      todayRepository.getLive,
    ).thenAnswer((_) async => const Live(round: 1, voters: 12));
    when(
      candidates.getCandidatesById,
    ).thenAnswer((_) async => candidatesById);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<TodayRepository>.value(value: todayRepository),
          RepositoryProvider<ResultsRepository>.value(
            value: MockResultsRepository(),
          ),
          RepositoryProvider<CandidateRepository>.value(value: candidates),
          RepositoryProvider<WebVoteRepository>.value(value: votes),
        ],
        child: routed(
          VotingSitePage(onCanVote: ({required canVote}) => told.add(canVote)),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  void myDayIs(MyDay? myDay) {
    when(votes.getMyDay).thenAnswer((_) async => myDay);
  }

  setUp(() {
    votes = MockWebVoteRepository();
    told = [];
  });

  testWidgets('a visitor who has not voted opens the ballot', (tester) async {
    myDayIs(null);
    await pumpPage(tester);

    await tester.tap(find.text('Voter au 1er tour'));
    await tester.pumpAndSettle();

    expect(find.text('page /vote'), findsOneWidget);
    expect(told.last, isTrue);
  });

  testWidgets('a voter sees their stamp, and no button', (tester) async {
    myDayIs(
      const MyDay(votedRound1: true, votedRound2: false, renewing: false),
    );
    await pumpPage(tester);

    expect(find.byType(CeremonyStamp), findsOneWidget);
    expect(find.text('Résultats à 18h'), findsOneWidget);
    expect(find.text('Voter au 1er tour'), findsNothing);
    expect(told.last, isFalse);
  });

  testWidgets('a vote counts as soon as the visitor is back', (tester) async {
    myDayIs(null);
    await pumpPage(tester);
    expect(find.text('12'), findsOneWidget);

    await tester.tap(find.text('Voter au 1er tour'));
    await tester.pumpAndSettle();
    myDayIs(
      const MyDay(votedRound1: true, votedRound2: false, renewing: false),
    );
    await tester.tap(find.text('Fermer'));
    await tester.pumpAndSettle();

    expect(find.text('13'), findsOneWidget);
  });

  testWidgets('a renewal of the app shows, and the vote stays possible', (
    tester,
  ) async {
    myDayIs(
      const MyDay(votedRound1: false, votedRound2: false, renewing: true),
    );
    await pumpPage(tester);

    expect(find.text("Vote d'hier reconduit"), findsOneWidget);
    expect(told.last, isFalse);
    await tester.tap(find.text('Ou revoter pour le 1er tour'));
    await tester.pumpAndSettle();

    expect(find.text('page /vote'), findsOneWidget);
  });

  testWidgets('a closed website sends to the app', (tester) async {
    final launcher = FakeLinkLauncher();
    UrlLauncherPlatform.instance = launcher;
    when(votes.getMyDay).thenThrow(const WebVoteClosed());
    await pumpPage(tester);

    expect(find.text(webClosedText), findsOneWidget);
    expect(told.last, isFalse);
    expect(find.text('Voter au 1er tour'), findsNothing);
    await tester.tap(find.text("Voter dans l'application"));

    expect(launcher.opened, endsWith('/app'));
  });

  testWidgets('outside the voting hours, there is no button', (tester) async {
    await pumpPage(tester, open: false);

    expect(find.text('Vote fermé'), findsOneWidget);
    expect(find.text('Voter au 1er tour'), findsNothing);
    expect(told.last, isFalse);
    verifyNever(votes.getMyDay);
  });
}
