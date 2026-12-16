import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/today.dart';
import 'package:votidien/ui/core/baro_button.dart';
import 'package:votidien/ui/core/ceremony_parts.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/core/vote_action.dart';

import '../../helpers/fixtures.dart';

MyDay _myDay({
  bool votedRound1 = false,
  bool votedRound2 = false,
  bool renewing = false,
}) {
  return MyDay(
    votedRound1: votedRound1,
    votedRound2: votedRound2,
    renewing: renewing,
  );
}

void main() {
  late int votes;

  setUp(() => votes = 0);

  Future<void> pumpAction(
    WidgetTester tester, {
    required MyDay? myDay,
    int round = 1,
  }) {
    return tester.pumpWidget(
      themed(
        Scaffold(
          backgroundColor: baroBlue,
          body: VoteAction(
            open: openRound(round: round),
            myDay: myDay,
            onVote: () => votes++,
          ),
        ),
      ),
    );
  }

  void expectBallotButton(WidgetTester tester, String label) {
    expect(find.text(label), findsOneWidget);
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.style?.backgroundColor?.resolve({}), baroRed);
    expect(find.byType(CeremonyStamp), findsNothing);
    expect(find.text("Vote d'hier reconduit"), findsNothing);
  }

  testWidgets('nobody signed in: a red button leads to the ballot', (
    tester,
  ) async {
    await pumpAction(tester, myDay: null);

    expectBallotButton(tester, 'Voter au 1er tour');
    await tester.tap(find.byType(BaroButton));
    expect(votes, 1);
  });

  testWidgets('a voter who has not voted yet gets the button', (
    tester,
  ) async {
    await pumpAction(tester, myDay: _myDay(votedRound2: true));

    expectBallotButton(tester, 'Voter au 1er tour');
    await tester.tap(find.byType(BaroButton));
    expect(votes, 1);
  });

  testWidgets('in the duel, a renewal still keeps the button', (
    tester,
  ) async {
    await pumpAction(
      tester,
      myDay: _myDay(votedRound1: true, renewing: true),
      round: 2,
    );

    expectBallotButton(tester, 'Voter au 2nd tour');
  });

  testWidgets('a voter who has voted sees the stamp and the closing', (
    tester,
  ) async {
    await pumpAction(tester, myDay: _myDay(votedRound1: true, renewing: true));

    expect(find.byType(CeremonyStamp), findsOneWidget);
    expect(find.text('A voté'), findsOneWidget);
    expect(find.text('Résultats à 18h'), findsOneWidget);
    expect(find.byType(BaroButton), findsNothing);
    expect(find.text("Vote d'hier reconduit"), findsNothing);
    expect(find.byType(TextButton), findsNothing);
  });

  testWidgets('in the duel, the closing is the later one', (tester) async {
    await pumpAction(tester, myDay: _myDay(votedRound2: true), round: 2);

    expect(find.text('A voté'), findsOneWidget);
    expect(find.text('Résultats à 20h'), findsOneWidget);
    expect(find.byType(BaroButton), findsNothing);
  });

  testWidgets('a renewal says so, and keeps the ballot one tap away', (
    tester,
  ) async {
    await pumpAction(tester, myDay: _myDay(renewing: true));

    expect(find.text("Vote d'hier reconduit"), findsOneWidget);
    expect(find.text('Ou revoter pour le 1er tour'), findsOneWidget);
    expect(find.byType(BaroButton), findsNothing);
    expect(find.byType(CeremonyStamp), findsNothing);
    expect(find.textContaining('Résultats'), findsNothing);

    await tester.tap(find.text('Ou revoter pour le 1er tour'));
    expect(votes, 1);
  });
}
