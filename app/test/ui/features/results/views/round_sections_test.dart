import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/party_logo.dart';
import 'package:votidien/ui/core/portrait.dart';
import 'package:votidien/ui/features/results/views/ranking.dart';
import 'package:votidien/ui/features/results/views/round_sections.dart';
import 'package:votidien/ui/features/results/views/winner_panel.dart';

import '../../../../helpers/fixtures.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget child) async {
    // A phone, tall enough for a whole round.
    tester.view.physicalSize = const Size(1170, 4000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      themed(
        Scaffold(
          body: SingleChildScrollView(
            child: Column(children: [const Text('Ailleurs'), child]),
          ),
        ),
      ),
    );
  }

  Future<void> pumpSection(
    WidgetTester tester,
    RoundResult round, {
    Map<String, Candidate>? candidates,
  }) {
    return pump(
      tester,
      RoundSection(round: round, candidates: candidates ?? candidatesById),
    );
  }

  group('a round', () {
    testWidgets('the first is named, with its voters and its ranking', (
      tester,
    ) async {
      await pumpSection(tester, firstRound);

      expect(find.text('1er tour'), findsOneWidget);
      expect(find.text(votersText(10)), findsOneWidget);
      final ranking = tester.widget<RoundRanking>(find.byType(RoundRanking));
      expect(ranking.round, firstRound);
      expect(ranking.candidates, candidatesById);
      expect(find.byType(DuelSummary), findsNothing);
    });

    testWidgets('the duel stands face to face', (tester) async {
      await pumpSection(tester, secondRound);

      expect(find.text('2nd tour'), findsOneWidget);
      expect(find.text(votersText(10)), findsOneWidget);
      final duel = tester.widget<DuelSummary>(find.byType(DuelSummary));
      expect(duel.round, secondRound);
      expect(duel.candidates, candidatesById);
      expect(find.byType(RoundRanking), findsNothing);
    });

    testWidgets('a duel with one candidate is a plain ranking', (
      tester,
    ) async {
      const round = RoundResult(
        round: 2,
        voters: 1,
        ranking: [Place(candidateId: 'alix', votes: 1, shareTenths: 1000)],
      );
      await pumpSection(tester, round);

      expect(find.byType(DuelSummary), findsNothing);
      expect(find.byType(RoundRanking), findsOneWidget);
    });

    testWidgets('a first round of two is still a ranking', (tester) async {
      const round = RoundResult(
        round: 1,
        voters: 10,
        ranking: [
          Place(candidateId: 'alix', votes: 6, shareTenths: 600),
          Place(candidateId: 'basile', votes: 4, shareTenths: 400),
        ],
      );
      await pumpSection(tester, round);

      expect(find.byType(DuelSummary), findsNothing);
      expect(find.byType(RoundRanking), findsOneWidget);
    });

    testWidgets('says how many voted blank', (tester) async {
      const round = RoundResult(
        round: 1,
        voters: 10,
        blankVotes: 3,
        ranking: [Place(candidateId: 'alix', votes: 7, shareTenths: 1000)],
      );
      await pumpSection(tester, round);

      expect(find.text(blankText(3, 10)), findsOneWidget);
    });

    testWidgets('without a blank vote, no line', (tester) async {
      await pumpSection(tester, firstRound);

      expect(find.textContaining('Votes blancs'), findsNothing);
    });
  });

  group('the duel', () {
    Finder side(String text) {
      return find.descendant(
        of: find.byType(DuelSummary),
        matching: find.text(text),
      );
    }

    testWidgets('gives each side its share, face and party', (tester) async {
      await pump(
        tester,
        DuelSummary(round: secondRound, candidates: candidatesById),
      );

      for (final text in [
        percentText(600),
        percentText(400),
        'Alix Moreau',
        'Basile Renard',
        'Parti alix',
        'Parti basile',
      ]) {
        expect(side(text), findsOneWidget);
      }
      expect(find.byType(Portrait), findsNWidgets(2));
      expect(find.byType(PartyLogo), findsNWidgets(2));
    });

    testWidgets('puts the first on the left', (tester) async {
      await pump(
        tester,
        DuelSummary(round: secondRound, candidates: candidatesById),
      );

      expect(
        tester.getCenter(side('Alix Moreau')).dx,
        lessThan(tester.getCenter(side('Basile Renard')).dx),
      );
    });

    testWidgets('sizes its bar on the two shares', (tester) async {
      await pump(
        tester,
        DuelSummary(round: secondRound, candidates: candidatesById),
      );

      final bar = tester.widget<DuelBar>(find.byType(DuelBar));
      expect(bar.first, secondRound.ranking.first);
      expect(bar.second, secondRound.ranking.last);
    });

    testWidgets('a side keeps its share without its candidate', (
      tester,
    ) async {
      await pump(
        tester,
        DuelSummary(round: secondRound, candidates: {basile.id: basile}),
      );

      expect(side(percentText(600)), findsOneWidget);
      expect(side('Alix Moreau'), findsNothing);
      expect(side('Basile Renard'), findsOneWidget);
      expect(find.byType(Portrait), findsOneWidget);
    });

    testWidgets('a screen reader hears each side on its own', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(
        tester,
        DuelSummary(round: secondRound, candidates: candidatesById),
      );

      final label = tester.getSemantics(side('Parti alix')).label;
      expect(label, contains(percentText(600)));
      expect(label, isNot(contains('Basile Renard')));
      expect(label, isNot(contains('Ailleurs')));
      handle.dispose();
    });
  });
}
