import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/today.dart';
import 'package:votidien/ui/core/day_strip.dart';
import 'package:votidien/ui/features/home/bloc/home_bloc.dart';
import 'package:votidien/ui/features/home/views/live_panel.dart';
import 'package:votidien/ui/features/home/views/open_vote.dart';

import '../../../../helpers/fixtures.dart';

void main() {
  const voted = MyDay(votedRound1: true, votedRound2: false, renewing: false);

  HomeLoaded loaded(Today day, {MyDay? myDay, bool closing = false}) {
    return HomeLoaded(
      today: day,
      deadline: DateTime.now().add(const Duration(hours: 1)),
      live: const Live(round: 1, voters: 12),
      latest: null,
      candidates: candidatesById,
      myDay: myDay,
      closing: closing,
    );
  }

  Future<void> pumpPanel(WidgetTester tester, HomeLoaded state) async {
    await tester.pumpWidget(themed(Scaffold(body: LivePanel(state: state))));
  }

  List<RoundStep> steps(Today day) {
    return [for (final segment in daySegments(day)) segment.step];
  }

  group('the rounds of the day', () {
    test('before the opening, both rounds are to come', () {
      final segments = daySegments(today());

      expect(
        [
          for (final segment in segments)
            (segment.round, segment.opens, segment.closes, segment.step),
        ],
        [
          (1, '08:00', '18:00', RoundStep.coming),
          (2, '18:00', '20:00', RoundStep.coming),
        ],
      );
    });

    test('the first round open is live, the second to come', () {
      expect(steps(today(open: openRound())), [
        RoundStep.live,
        RoundStep.coming,
      ]);
    });

    test('the second round open leaves the first done', () {
      expect(steps(today(open: openRound(round: 2))), [
        RoundStep.done,
        RoundStep.live,
      ]);
    });

    test('after the first closing of the day, only the first is done', () {
      final day = today(
        lastClosure: const Closure(day: '2027-01-12', round: 1),
      );

      expect(steps(day), [RoundStep.done, RoundStep.coming]);
    });

    test('after the evening, both rounds are done', () {
      final day = today(
        lastClosure: const Closure(day: '2027-01-12', round: 2),
      );

      expect(steps(day), [RoundStep.done, RoundStep.done]);
    });

    test("yesterday's evening leaves today's rounds to come", () {
      final day = today(
        lastClosure: const Closure(day: '2027-01-11', round: 2),
      );

      expect(steps(day), [RoundStep.coming, RoundStep.coming]);
    });

    test('between the real rounds, the duel is the only round', () {
      final segments = daySegments(
        today(open: openRound(round: 2), duelOnly: true),
      );

      expect(
        [
          for (final segment in segments)
            (segment.round, segment.opens, segment.closes, segment.step),
        ],
        [(2, '08:00', '20:00', RoundStep.live)],
      );
    });
  });

  group('an open round', () {
    testWidgets('shows the day, the strip and the way to vote', (
      tester,
    ) async {
      await pumpPanel(tester, loaded(today(open: openRound())));

      expect(find.text("Aujourd'hui"), findsOneWidget);
      expect(find.text('mardi 12 janvier'), findsOneWidget);
      expect(find.byType(DayStrip), findsOneWidget);
      expect(find.byType(OpenVote), findsOneWidget);
      expect(find.text('Voter au 1er tour'), findsOneWidget);
      expect(find.text('Vote fermé'), findsNothing);
      expect(find.text('Calcul en cours…'), findsNothing);
    });

    testWidgets('the strip follows the rounds of the day', (tester) async {
      await pumpPanel(tester, loaded(today(open: openRound(round: 2))));

      final strip = tester.widget<DayStrip>(find.byType(DayStrip));
      expect(strip.segments.map((segment) => segment.step), [
        RoundStep.done,
        RoundStep.live,
      ]);
    });

    testWidgets('without a session, no watermark', (tester) async {
      await pumpPanel(tester, loaded(today(open: openRound())));

      expect(find.byType(VotedWatermark), findsNothing);
    });

    testWidgets('a vote of this round shows the watermark', (tester) async {
      await pumpPanel(tester, loaded(today(open: openRound()), myDay: voted));

      expect(find.byType(VotedWatermark), findsOneWidget);
      expect(find.text('Résultats à 18h'), findsOneWidget);
    });

    testWidgets('a vote of the first round leaves the second without one', (
      tester,
    ) async {
      await pumpPanel(
        tester,
        loaded(today(open: openRound(round: 2)), myDay: voted),
      );

      expect(find.byType(VotedWatermark), findsNothing);
      expect(find.text('Voter au 2nd tour'), findsOneWidget);
    });
  });

  group('at the closing', () {
    testWidgets('the count is under way, with no way to vote', (tester) async {
      await pumpPanel(
        tester,
        loaded(today(open: openRound()), myDay: voted, closing: true),
      );

      expect(find.text('1er tour terminé'), findsOneWidget);
      expect(find.text('Calcul en cours…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        find.text('Les résultats arrivent dans quelques secondes.'),
        findsOneWidget,
      );
      expect(find.byType(OpenVote), findsNothing);
      expect(find.byType(DayStrip), findsOneWidget);
    });

    testWidgets('a vote still counted has no watermark', (tester) async {
      await pumpPanel(
        tester,
        loaded(today(open: openRound()), myDay: voted, closing: true),
      );

      expect(find.byType(VotedWatermark), findsNothing);
    });

    testWidgets('the duel names its own round', (tester) async {
      await pumpPanel(
        tester,
        loaded(today(open: openRound(round: 2)), closing: true),
      );

      expect(find.text('2nd tour terminé'), findsOneWidget);
    });
  });

  group('a closed vote', () {
    testWidgets('before the opening, says when it opens', (tester) async {
      await pumpPanel(tester, loaded(today()));

      expect(find.text('Vote fermé'), findsOneWidget);
      expect(find.text('Ouverture à 8h.'), findsOneWidget);
      expect(find.byType(DayStrip), findsOneWidget);
      expect(find.byType(OpenVote), findsNothing);
    });

    testWidgets('after the evening, the next vote is tomorrow', (
      tester,
    ) async {
      await pumpPanel(
        tester,
        loaded(today(lastClosure: const Closure(day: '2027-01-12', round: 2))),
      );

      expect(find.text('Vote fermé'), findsOneWidget);
      expect(find.text('Prochain vote demain à 8h.'), findsOneWidget);
    });

    testWidgets('after the first round only, it opens again today', (
      tester,
    ) async {
      await pumpPanel(
        tester,
        loaded(today(lastClosure: const Closure(day: '2027-01-12', round: 1))),
      );

      expect(find.text('Ouverture à 8h.'), findsOneWidget);
      expect(find.textContaining('demain'), findsNothing);
    });

    testWidgets("yesterday's evening is no reason to wait for tomorrow", (
      tester,
    ) async {
      await pumpPanel(
        tester,
        loaded(today(lastClosure: const Closure(day: '2027-01-11', round: 2))),
      );

      expect(find.text('Ouverture à 8h.'), findsOneWidget);
      expect(find.textContaining('demain'), findsNothing);
    });

    testWidgets('a pause hides the strip, the vote and the watermark', (
      tester,
    ) async {
      await pumpPanel(
        tester,
        loaded(
          today(status: AppStatus.paused, open: openRound()),
          myDay: voted,
        ),
      );

      expect(find.text('Vote suspendu'), findsOneWidget);
      expect(find.text('Le vote reprendra dès que possible.'), findsOneWidget);
      expect(find.byType(DayStrip), findsNothing);
      expect(find.byType(OpenVote), findsNothing);
      expect(find.byType(VotedWatermark), findsNothing);
      expect(find.text("Aujourd'hui"), findsOneWidget);
    });

    testWidgets('after the election, the barometer is over', (tester) async {
      await pumpPanel(
        tester,
        loaded(
          today(status: AppStatus.finished, open: openRound()),
          myDay: voted,
        ),
      );

      expect(find.text('Baromètre terminé'), findsOneWidget);
      expect(
        find.text("L'élection est passée. Merci d'avoir voté."),
        findsOneWidget,
      );
      expect(find.byType(DayStrip), findsNothing);
      expect(find.byType(OpenVote), findsNothing);
      expect(find.byType(VotedWatermark), findsNothing);
    });
  });
}
