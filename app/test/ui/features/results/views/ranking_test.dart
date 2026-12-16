import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/party_logo.dart';
import 'package:votidien/ui/core/portrait.dart';
import 'package:votidien/ui/features/results/views/ranking.dart';

import '../../../../helpers/fixtures.dart';

const alixFirst = Place(candidateId: 'alix', votes: 6, shareTenths: 600);

void main() {
  Future<void> pump(WidgetTester tester, Widget child) async {
    // A phone, tall enough for every row.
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

  Future<void> pumpRanking(
    WidgetTester tester,
    RoundResult round, {
    Map<String, Candidate>? candidates,
  }) {
    return pump(
      tester,
      RoundRanking(round: round, candidates: candidates ?? candidatesById),
    );
  }

  List<double?> bars(WidgetTester tester) {
    return [
      for (final bar in tester.widgetList<FractionallySizedBox>(
        find.byType(FractionallySizedBox),
      ))
        bar.widthFactor,
    ];
  }

  Finder inRow(int index, Finder matching) {
    return find.descendant(
      of: find.byType(RankRow).at(index),
      matching: matching,
    );
  }

  group('a ranking', () {
    testWidgets('puts the leader on a card, with the lead', (tester) async {
      await pumpRanking(tester, firstRound);

      final card = find.byType(LeaderCard);
      expect(card, findsOneWidget);
      final leader = tester.widget<LeaderCard>(card);
      expect(leader.candidate, alix);
      expect(leader.place, alixFirst);
      expect(leader.lead, "${pointsText(300)} d'écart avec Basile Renard");
    });

    testWidgets('lists the others under the leader, in order', (
      tester,
    ) async {
      await pumpRanking(tester, firstRound);

      expect(find.byType(RankRow), findsNWidgets(2));
      expect(inRow(0, find.text('Basile Renard')), findsOneWidget);
      expect(inRow(0, find.text(percentText(300))), findsOneWidget);
      expect(inRow(1, find.text('Camille Aubert')), findsOneWidget);
      expect(inRow(1, find.text(percentText(100))), findsOneWidget);
    });

    testWidgets('sizes each bar on the leader', (tester) async {
      await pumpRanking(tester, firstRound);

      expect(bars(tester), [0.5, 1 / 6]);
    });

    testWidgets('names a tie as a tie', (tester) async {
      const round = RoundResult(
        round: 1,
        voters: 2,
        ranking: [
          Place(candidateId: 'alix', votes: 1, shareTenths: 500),
          Place(candidateId: 'basile', votes: 1, shareTenths: 500),
        ],
      );
      await pumpRanking(tester, round);

      expect(find.text('À égalité avec Basile Renard'), findsOneWidget);
      expect(find.textContaining("d'écart"), findsNothing);
    });

    testWidgets('a lone candidate leads over nobody', (tester) async {
      const round = RoundResult(round: 1, voters: 1, ranking: [alixFirst]);
      await pumpRanking(tester, round);

      expect(find.byType(LeaderCard), findsOneWidget);
      expect(tester.widget<LeaderCard>(find.byType(LeaderCard)).lead, isNull);
      expect(find.byType(RankRow), findsNothing);
    });

    testWidgets('a second missing from the list leaves no lead', (
      tester,
    ) async {
      await pumpRanking(
        tester,
        firstRound,
        candidates: {alix.id: alix, camille.id: camille},
      );

      expect(tester.widget<LeaderCard>(find.byType(LeaderCard)).lead, isNull);
      expect(find.byType(RankRow), findsOneWidget);
      expect(inRow(0, find.text('Camille Aubert')), findsOneWidget);
    });

    testWidgets('a leader missing from the list leaves plain rows', (
      tester,
    ) async {
      await pumpRanking(
        tester,
        firstRound,
        candidates: {basile.id: basile, camille.id: camille},
      );

      expect(find.byType(LeaderCard), findsNothing);
      expect(find.byType(RankRow), findsNWidgets(2));
      expect(inRow(0, find.text('Basile Renard')), findsOneWidget);
      expect(bars(tester), [0.5, 1 / 6]);
    });

    testWidgets('nobody leads a round without votes', (tester) async {
      const round = RoundResult(
        round: 1,
        voters: 0,
        ranking: [
          Place(candidateId: 'alix', votes: 0, shareTenths: 0),
          Place(candidateId: 'basile', votes: 0, shareTenths: 0),
        ],
      );
      await pumpRanking(tester, round);

      expect(find.byType(LeaderCard), findsNothing);
      expect(find.byType(RankRow), findsNWidgets(2));
      expect(inRow(0, find.text('Alix Moreau')), findsOneWidget);
      expect(bars(tester), [0.0, 0.0]);
    });

    testWidgets('a single voter is enough to lead', (tester) async {
      const round = RoundResult(round: 1, voters: 1, ranking: [alixFirst]);
      await pumpRanking(tester, round);

      expect(find.byType(LeaderCard), findsOneWidget);
    });
  });

  group('the card of the leader', () {
    testWidgets('shows who leads, their party and their share', (
      tester,
    ) async {
      await pump(
        tester,
        LeaderCard(candidate: alix, place: alixFirst, lead: 'Loin devant'),
      );

      final card = find.byType(LeaderCard);
      for (final text in [
        'En tête',
        'Alix Moreau',
        'Parti alix',
        percentText(600),
        'Loin devant',
      ]) {
        expect(
          find.descendant(of: card, matching: find.text(text)),
          findsOneWidget,
        );
      }
      expect(
        find.descendant(of: card, matching: find.byType(Portrait)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.byType(PartyLogo)),
        findsOneWidget,
      );
    });

    testWidgets('without a lead, says nothing more', (tester) async {
      await pump(
        tester,
        LeaderCard(candidate: alix, place: alixFirst, lead: null),
      );

      expect(find.text('Alix Moreau'), findsOneWidget);
      expect(find.text('Loin devant'), findsNothing);
    });

    testWidgets('a screen reader hears it as one card', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(
        tester,
        LeaderCard(candidate: alix, place: alixFirst, lead: 'Loin devant'),
      );

      final label = tester.getSemantics(find.text('Parti alix')).label;
      expect(label, contains('En tête'));
      expect(label, contains('Loin devant'));
      expect(label, isNot(contains('Ailleurs')));
      handle.dispose();
    });
  });

  group('a row', () {
    const basileThird = Place(
      candidateId: 'basile',
      votes: 3,
      shareTenths: 300,
    );

    testWidgets('shows the candidate, their share and their party', (
      tester,
    ) async {
      await pump(
        tester,
        RankRow(candidate: basile, place: basileThird, highestTenths: 600),
      );

      final row = find.byType(RankRow);
      for (final text in ['Basile Renard', percentText(300), 'Parti basile']) {
        expect(
          find.descendant(of: row, matching: find.text(text)),
          findsOneWidget,
        );
      }
      expect(
        find.descendant(of: row, matching: find.byType(Portrait)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: row, matching: find.byType(PartyLogo)),
        findsOneWidget,
      );
      expect(bars(tester), [0.5]);
    });

    testWidgets('a share of nobody has an empty bar', (tester) async {
      await pump(
        tester,
        RankRow(
          candidate: basile,
          place: const Place(candidateId: 'basile', votes: 0, shareTenths: 0),
          highestTenths: 0,
        ),
      );

      expect(bars(tester), [0.0]);
    });

    testWidgets('a screen reader hears it as one row', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(
        tester,
        RankRow(candidate: basile, place: basileThird, highestTenths: 600),
      );

      final label = tester.getSemantics(find.text('Parti basile')).label;
      expect(label, contains(percentText(300)));
      expect(label, isNot(contains('Ailleurs')));
      handle.dispose();
    });
  });
}
