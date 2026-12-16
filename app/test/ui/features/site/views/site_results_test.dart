import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/ui/core/bar_race.dart';
import 'package:votidien/ui/core/duel_race.dart';
import 'package:votidien/ui/core/round_tabs.dart';
import 'package:votidien/ui/features/home/views/first_round_share.dart';
import 'package:votidien/ui/features/home/views/latest_results.dart';
import 'package:votidien/ui/features/site/views/site_results.dart';

import '../../../../helpers/fixtures.dart';

/// A day with its two rounds.
DayResult evening(String day) {
  return DayResult(
    day: day,
    winnerId: 'alix',
    rounds: const [firstRound, secondRound],
  );
}

void main() {
  Future<void> pumpResults(
    WidgetTester tester,
    DayResult day, {
    List<DayResult> history = const [],
  }) async {
    await tester.pumpWidget(
      themed(
        Scaffold(
          body: SingleChildScrollView(
            child: SiteResults(
              today: today(),
              day: day,
              history: history,
              candidates: candidatesById,
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('show the evening, then the replay of its first round', (
    tester,
  ) async {
    await pumpResults(
      tester,
      evening('2027-01-11'),
      history: [evening('2027-01-10')],
    );

    final title = tester.widget<EveningTitle>(find.byType(EveningTitle));
    expect(title.day, evening('2027-01-11'));
    expect(find.text('Hier soir'), findsOneWidget);
    expect(tester.widget<RoundTabs>(find.byType(RoundTabs)).initialRound, 1);
    final race = tester.widget<BarRace>(find.byType(BarRace));
    expect(race.frames.map((frame) => frame.day), [
      '2027-01-10',
      '2027-01-11',
    ]);
    expect(race.candidates, candidatesById);
    expect(find.byType(DuelRace), findsNothing);
  });

  testWidgets('offer nothing to share, unlike the app', (tester) async {
    await pumpResults(tester, evening('2027-01-11'));

    expect(find.byType(FirstRoundShareButton), findsNothing);
    expect(tester.widget<RoundTabs>(find.byType(RoundTabs)).trailing, isNull);
  });

  testWidgets("open on tonight's duel once it is out", (tester) async {
    await pumpResults(tester, evening('2027-01-12'));

    expect(find.text('Ce soir'), findsOneWidget);
    expect(tester.widget<RoundTabs>(find.byType(RoundTabs)).initialRound, 2);
    final race = tester.widget<DuelRace>(find.byType(DuelRace));
    expect(race.frames.single.places, [('alix', 600), ('basile', 400)]);
    expect(race.candidates, candidatesById);
  });

  testWidgets('wait for a missing first round', (tester) async {
    const duelOnly = DayResult(
      day: '2027-01-11',
      winnerId: 'alix',
      rounds: [secondRound],
    );
    await pumpResults(tester, duelOnly);

    expect(find.text('Résultats du 1er tour à 18h.'), findsOneWidget);
    expect(find.byType(BarRace), findsNothing);
  });

  testWidgets('the duel tab replays the duels up to the day', (tester) async {
    await pumpResults(
      tester,
      evening('2027-01-11'),
      history: [evening('2027-01-10')],
    );

    await tester.tap(find.text('2nd tour'));
    await tester.pump();

    final race = tester.widget<DuelRace>(find.byType(DuelRace));
    expect(race.frames.map((frame) => frame.day), [
      '2027-01-10',
      '2027-01-11',
    ]);
  });

  testWidgets('the duel tab waits for a duel still to come', (tester) async {
    await pumpResults(tester, dayWithFirstRound);

    expect(find.text('Résultats du 1er tour'), findsOneWidget);
    await tester.tap(find.text('2nd tour'));
    await tester.pump();

    expect(find.text('Résultats du duel à 20h.'), findsOneWidget);
    expect(find.byType(DuelRace), findsNothing);
  });
}
