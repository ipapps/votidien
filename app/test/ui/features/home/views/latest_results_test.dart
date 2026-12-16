import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/domain/models/today.dart';
import 'package:votidien/ui/core/bar_race.dart';
import 'package:votidien/ui/core/duel_race.dart';
import 'package:votidien/ui/core/round_tabs.dart';
import 'package:votidien/ui/features/home/views/first_round_share.dart';
import 'package:votidien/ui/features/home/views/latest_results.dart';

import '../../../../helpers/fixtures.dart';

/// A day with its two rounds, won by [winnerId].
DayResult evening(String day, {String winnerId = 'alix'}) {
  return DayResult(
    day: day,
    winnerId: winnerId,
    rounds: const [
      firstRound,
      secondRound,
    ],
  );
}

const duelOnlyDay = DayResult(
  day: '2027-01-11',
  winnerId: 'alix',
  rounds: [secondRound],
);

void main() {
  group('the replay of the first round', () {
    test('runs from the earlier evenings up to the day, the day last', () {
      final frames = raceFrames(
        [evening('2027-01-09'), evening('2027-01-10'), evening('2027-01-13')],
        evening('2027-01-11'),
      );

      expect(frames.map((frame) => frame.day), [
        '2027-01-09',
        '2027-01-10',
        '2027-01-11',
      ]);
    });

    test('takes the day once, even when the history holds it', () {
      final frames = raceFrames(
        [evening('2027-01-10'), evening('2027-01-11')],
        evening('2027-01-11'),
      );

      expect(frames.map((frame) => frame.day), ['2027-01-10', '2027-01-11']);
    });

    test('skips an evening without a first round', () {
      final frames = raceFrames(const [duelOnlyDay], evening('2027-01-12'));

      expect(frames.map((frame) => frame.day), ['2027-01-12']);
    });

    test('counts every voter, the blank vote included', () {
      const day = DayResult(
        day: '2027-01-11',
        winnerId: null,
        rounds: [
          RoundResult(
            round: 1,
            voters: 10,
            blankVotes: 2,
            ranking: [
              Place(candidateId: 'alix', votes: 5, shareTenths: 625),
              Place(candidateId: 'basile', votes: 3, shareTenths: 375),
            ],
          ),
        ],
      );

      final frame = raceFrames(const [], day).single;

      expect(frame.day, '2027-01-11');
      expect(frame.shares, {'alix': 500, 'basile': 300});
      expect(frame.blank, 200);
      expect(frame.voters, 10);
      expect(frame.votes, {'alix': 5, 'basile': 3});
      expect(frame.blankVotes, 2);
    });
  });

  group('the replay of the duel', () {
    test('runs up to the day, and skips an evening without a duel', () {
      final frames = duelFrames(
        [dayWithFirstRound, evening('2027-01-10'), evening('2027-01-13')],
        evening('2027-01-11'),
      );

      expect(frames.map((frame) => frame.day), ['2027-01-10', '2027-01-11']);
    });

    test('takes the day once, even when the history holds it', () {
      final frames = duelFrames(
        [evening('2027-01-11')],
        evening('2027-01-11'),
      );

      expect(frames.map((frame) => frame.day), ['2027-01-11']);
    });

    test('puts the winner first, with the expressed shares', () {
      final frame = duelFrames(const [], evening('2027-01-11')).single;

      expect(frame.places, [('alix', 600), ('basile', 400)]);
      expect(frame.voters, 10);
      expect(frame.blankVotes, 0);
    });

    test('puts the winner first even when listed second', () {
      final frame = duelFrames(
        const [],
        evening('2027-01-11', winnerId: 'basile'),
      ).single;

      expect(frame.places, [('basile', 400), ('alix', 600)]);
    });

    test('keeps the blank votes of the duel', () {
      const day = DayResult(
        day: '2027-01-11',
        winnerId: 'alix',
        rounds: [
          RoundResult(
            round: 2,
            voters: 12,
            blankVotes: 2,
            ranking: [
              Place(candidateId: 'alix', votes: 6, shareTenths: 600),
              Place(candidateId: 'basile', votes: 4, shareTenths: 400),
            ],
          ),
        ],
      );

      final frame = duelFrames(const [], day).single;

      expect(frame.voters, 12);
      expect(frame.blankVotes, 2);
    });
  });

  group('the title of the evening', () {
    test('today, before the duel, names the first round', () {
      expect(
        eveningTitle(today(), dayWithFirstRound),
        'Résultats du 1er tour',
      );
    });

    test('today, once the duel is out, is tonight', () {
      expect(eveningTitle(today(), evening('2027-01-12')), 'Ce soir');
    });

    test('a day ahead of the phone is still tonight', () {
      expect(eveningTitle(today(), evening('2027-01-13')), 'Ce soir');
    });

    test('the day before is yesterday evening', () {
      expect(eveningTitle(today(), evening('2027-01-11')), 'Hier soir');
    });

    test('two days ago goes by its weekday', () {
      expect(eveningTitle(today(), evening('2027-01-10')), 'Dimanche soir');
    });

    test('six days ago still goes by its weekday', () {
      expect(eveningTitle(today(), evening('2027-01-06')), 'Mercredi soir');
    });

    test('a week ago goes by its date', () {
      expect(eveningTitle(today(), evening('2027-01-05')), 'Le 5 janvier');
    });
  });

  group('the round shown first', () {
    test('is the duel once tonight it is out', () {
      expect(firstShownRound(today(), evening('2027-01-12')), 2);
    });

    test('is the first round while tonight has no duel', () {
      expect(firstShownRound(today(), dayWithFirstRound), 1);
    });

    test("is the first round for an earlier evening's duel", () {
      expect(firstShownRound(today(), evening('2027-01-11')), 1);
    });

    test('is the first round for an earlier evening without a duel', () {
      const earlier = DayResult(
        day: '2027-01-11',
        winnerId: null,
        rounds: [firstRound],
      );

      expect(firstShownRound(today(), earlier), 1);
    });
  });

  testWidgets('a screen reader hears the title as a heading', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      themed(
        Scaffold(
          body: EveningTitle(today: today(), day: evening('2027-01-11')),
        ),
      ),
    );

    expect(
      tester.getSemantics(find.text('Hier soir')),
      isSemantics(label: 'Hier soir', isHeader: true),
    );
    handle.dispose();
  });

  group('the latest results', () {
    Future<void> pumpResults(
      WidgetTester tester,
      DayResult day, {
      Today? on,
      List<DayResult> history = const [],
    }) async {
      await tester.pumpWidget(
        themed(
          Scaffold(
            body: SingleChildScrollView(
              child: LatestResults(
                today: on ?? today(),
                day: day,
                history: history,
                candidates: candidatesById,
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('show the evening, then its first round to share', (
      tester,
    ) async {
      await pumpResults(
        tester,
        evening('2027-01-11'),
        history: [evening('2027-01-10')],
      );

      expect(find.text('Hier soir'), findsOneWidget);
      final tabs = tester.widget<RoundTabs>(find.byType(RoundTabs));
      expect(tabs.initialRound, 1);
      final race = tester.widget<BarRace>(find.byType(BarRace));
      expect(race.frames.map((frame) => frame.day), [
        '2027-01-10',
        '2027-01-11',
      ]);
      expect(race.candidates, candidatesById);
      final share = tester.widget<FirstRoundShareButton>(
        find.byType(FirstRoundShareButton),
      );
      expect(share.frame.day, '2027-01-11');
      expect(share.candidates, candidatesById);
      expect(find.byType(DuelRace), findsNothing);
    });

    testWidgets("open on tonight's duel once it is out", (tester) async {
      await pumpResults(tester, evening('2027-01-12'));

      expect(find.text('Ce soir'), findsOneWidget);
      final tabs = tester.widget<RoundTabs>(find.byType(RoundTabs));
      expect(tabs.initialRound, 2);
      final race = tester.widget<DuelRace>(find.byType(DuelRace));
      expect(race.frames.single.places, [('alix', 600), ('basile', 400)]);
      expect(race.candidates, candidatesById);
      expect(find.byType(BarRace), findsNothing);
    });

    testWidgets('the share of the first round stays off the duel tab', (
      tester,
    ) async {
      await pumpResults(tester, evening('2027-01-12'));

      expect(find.byType(FirstRoundShareButton), findsNothing);
      await tester.tap(find.text('1er tour'));
      await tester.pump();
      expect(find.byType(FirstRoundShareButton), findsOneWidget);
    });

    testWidgets('wait for a missing first round, with nothing to share', (
      tester,
    ) async {
      await pumpResults(tester, duelOnlyDay);

      expect(find.text('Résultats du 1er tour à 18h.'), findsOneWidget);
      expect(find.byType(BarRace), findsNothing);
      expect(find.byType(FirstRoundShareButton), findsNothing);
    });

    testWidgets('the duel tab replays the duels up to the day', (
      tester,
    ) async {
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

    testWidgets('the duel tab says when a duel still to come is out', (
      tester,
    ) async {
      await pumpResults(tester, dayWithFirstRound);

      expect(find.text('Résultats du 1er tour'), findsOneWidget);
      await tester.tap(find.text('2nd tour'));
      await tester.pump();

      expect(find.text('Résultats du duel à 20h.'), findsOneWidget);
      expect(find.byType(DuelRace), findsNothing);
    });
  });

  testWidgets('a pending result says its message', (tester) async {
    await tester.pumpWidget(
      themed(const Scaffold(body: PendingResults('Résultats à 18h.'))),
    );

    expect(find.text('Résultats à 18h.'), findsOneWidget);
  });
}
