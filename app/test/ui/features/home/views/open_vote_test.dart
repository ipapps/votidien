import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/domain/models/today.dart';
import 'package:votidien/ui/core/ceremony_parts.dart';
import 'package:votidien/ui/core/countdown.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/vote_action.dart';
import 'package:votidien/ui/features/home/bloc/home_bloc.dart';
import 'package:votidien/ui/features/home/views/open_vote.dart';

import '../../../../helpers/fixtures.dart';
import '../../../../helpers/routed.dart';

class MockHomeBloc extends MockBloc<HomeEvent, HomeState> implements HomeBloc {}

void main() {
  late MockHomeBloc bloc;
  final deadline = DateTime.now().add(const Duration(hours: 1));

  HomeLoaded loaded({
    int? voters = 12345,
    DateTime? closes,
    bool counted = true,
    MyDay? myDay,
  }) {
    return HomeLoaded(
      today: today(open: openRound()),
      deadline: closes,
      live: counted ? Live(round: 1, voters: voters ?? 0) : null,
      latest: null,
      candidates: candidatesById,
      myDay: myDay,
    );
  }

  Future<void> pumpVote(WidgetTester tester, HomeLoaded state) async {
    await tester.pumpWidget(
      routed(
        BlocProvider<HomeBloc>.value(
          value: bloc,
          child: Scaffold(
            body: OpenVote(state: state, open: openRound()),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  setUp(() => bloc = MockHomeBloc());

  testWidgets('shows the voters, the time left and the way to vote', (
    tester,
  ) async {
    await pumpVote(tester, loaded(closes: deadline));

    expect(find.text(thousandsText(12345)), findsOneWidget);
    expect(find.text('votants'), findsOneWidget);
    expect(find.text('Fin dans'), findsOneWidget);
    final countdown = tester.widget<Countdown>(find.byType(Countdown));
    expect(countdown.deadline, deadline);
    expect(find.text('Voter au 1er tour'), findsOneWidget);
  });

  testWidgets('a single voter keeps the singular', (tester) async {
    await pumpVote(tester, loaded(voters: 1));

    expect(find.text('1'), findsOneWidget);
    expect(find.text('votant'), findsOneWidget);
    expect(find.text('votants'), findsNothing);
  });

  testWidgets('two voters take the plural', (tester) async {
    await pumpVote(tester, loaded(voters: 2));

    expect(find.text('votants'), findsOneWidget);
  });

  testWidgets('no count yet reads zero voter', (tester) async {
    await pumpVote(tester, loaded(counted: false));

    expect(find.text('0'), findsOneWidget);
    expect(find.text('votant'), findsOneWidget);
  });

  testWidgets('a time skipped by the clock has no countdown', (tester) async {
    await pumpVote(tester, loaded());

    expect(find.text('Fin dans'), findsNothing);
    expect(find.byType(Countdown), findsNothing);
    expect(find.text(thousandsText(12345)), findsOneWidget);
  });

  testWidgets('the action follows the day of the voter', (tester) async {
    const voted = MyDay(votedRound1: true, votedRound2: false, renewing: false);
    await pumpVote(tester, loaded(closes: deadline, myDay: voted));

    final action = tester.widget<VoteAction>(find.byType(VoteAction));
    expect(action.open, openRound());
    expect(action.myDay, voted);
    expect(find.byType(CeremonyStamp), findsOneWidget);
    expect(find.text('Voter au 1er tour'), findsNothing);
  });

  testWidgets('voting tells the home, then opens the ballot', (tester) async {
    await pumpVote(tester, loaded(closes: deadline));

    await tester.tap(find.text('Voter au 1er tour'));
    await tester.pumpAndSettle();

    verify(() => bloc.add(const HomeBallotOpened())).called(1);
    expect(find.text('page /vote'), findsOneWidget);
  });

  testWidgets('the watermark says « A voté », silent to a screen reader', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(themed(const Scaffold(body: VotedWatermark())));

    expect(find.text('A voté'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('A voté')), findsNothing);
    handle.dispose();
  });
}
