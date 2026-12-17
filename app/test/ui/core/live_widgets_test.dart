import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/bar_race.dart';
import 'package:votidien/ui/core/candidate_looks.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/pills.dart';
import 'package:votidien/ui/core/race_row.dart';
import 'package:votidien/ui/core/race_timeline.dart';
import 'package:votidien/ui/core/race_zone.dart';
import 'package:votidien/ui/core/round_tabs.dart';
import 'package:votidien/ui/core/theme.dart';

import '../../helpers/fixtures.dart';

/// Without the still animations of `themed`, as on a phone that allows motion.
Widget moving(Widget child) {
  return MaterialApp(
    theme: buildTheme(),
    home: Scaffold(body: child),
  );
}

double dotOpacity(WidgetTester tester) {
  final fade = tester.widget<FadeTransition>(
    find.descendant(
      of: find.byType(LiveDot),
      matching: find.byType(FadeTransition),
    ),
  );
  return fade.opacity.value;
}

String placeOf(WidgetTester tester, String name) {
  return tester.getTopLeft(find.text(name)).dy.toStringAsFixed(0);
}

const frames = [
  RaceFrame(day: '2027-01-10', shares: {'alix': 600, 'basile': 400}),
  RaceFrame(day: '2027-01-11', shares: {'alix': 300, 'basile': 700}),
];

/// Five months of evenings, from the launch on 1 December.
final List<RaceFrame> months = [
  for (var index = 0; index < 150; index++)
    RaceFrame(
      day: DateTime.utc(2026, 12, 1 + index).toIso8601String().substring(0, 10),
      shares: {'alix': 300 + index % 400, 'basile': 700 - index % 400},
    ),
];

void main() {
  group('the live dot', () {
    testWidgets('breathes', (tester) async {
      await tester.pumpWidget(moving(const LiveDot()));
      final start = dotOpacity(tester);

      await tester.pump(const Duration(milliseconds: 700));

      expect(dotOpacity(tester), lessThan(start));
    });

    testWidgets('stays still when less motion is asked', (tester) async {
      await tester.pumpWidget(themed(const Scaffold(body: LiveDot())));

      await tester.pump(const Duration(milliseconds: 700));

      expect(dotOpacity(tester), 1);
    });
  });

  group('the round tabs', () {
    testWidgets('open on the first round, then switch', (tester) async {
      await tester.pumpWidget(
        themed(
          const Scaffold(
            body: RoundTabs(first: Text('premier'), second: Text('second')),
          ),
        ),
      );
      expect(find.text('premier'), findsOneWidget);
      expect(find.text('second'), findsNothing);

      await tester.tap(find.text('2nd tour'));
      await tester.pump();

      expect(find.text('premier'), findsNothing);
      expect(find.text('second'), findsOneWidget);
    });

    testWidgets('can open on the second round', (tester) async {
      await tester.pumpWidget(
        themed(
          const Scaffold(
            body: RoundTabs(
              initialRound: 2,
              first: Text('premier'),
              second: Text('second'),
            ),
          ),
        ),
      );

      expect(find.text('second'), findsOneWidget);
      expect(find.text('premier'), findsNothing);
    });

    testWidgets('follow the round to show first when it changes', (
      tester,
    ) async {
      Widget tabs(int initialRound) => themed(
        Scaffold(
          body: RoundTabs(
            initialRound: initialRound,
            first: const Text('premier'),
            second: const Text('second'),
          ),
        ),
      );
      await tester.pumpWidget(tabs(1));
      expect(find.text('premier'), findsOneWidget);

      await tester.pumpWidget(tabs(2));
      expect(find.text('second'), findsOneWidget);

      // The same round again leaves the choice of the person alone.
      await tester.tap(find.text('1er tour'));
      await tester.pump();
      await tester.pumpWidget(tabs(2));
      expect(find.text('premier'), findsOneWidget);
    });
  });

  group('the race', () {
    testWidgets('opens on the last evening, ready to start again', (
      tester,
    ) async {
      await tester.pumpWidget(
        moving(BarRace(frames: frames, candidates: candidatesById)),
      );

      expect(find.text('lundi 11 janvier'), findsOneWidget);
      expect(find.text(percentText(700)), findsOneWidget);
      expect(find.byTooltip('Relancer'), findsOneWidget);
      expect(tester.widget<Slider>(find.byType(Slider)).value, 1);
    });

    testWidgets('plays the evenings in order, then stops on the last', (
      tester,
    ) async {
      await tester.pumpWidget(
        moving(BarRace(frames: frames, candidates: candidatesById)),
      );
      final basileAtEnd = placeOf(tester, 'Basile Renard');

      await tester.tap(find.byTooltip('Relancer'));
      await tester.pump();
      expect(find.text('dimanche 10 janvier'), findsOneWidget);
      expect(find.byTooltip('Pause'), findsOneWidget);
      expect(placeOf(tester, 'Alix Moreau'), basileAtEnd);

      await tester.pumpAndSettle();
      expect(find.text('lundi 11 janvier'), findsOneWidget);
      expect(placeOf(tester, 'Basile Renard'), basileAtEnd);
      expect(find.byTooltip('Relancer'), findsOneWidget);
    });

    testWidgets('a pause holds the evening, and play goes on', (
      tester,
    ) async {
      await tester.pumpWidget(
        moving(BarRace(frames: frames, candidates: candidatesById)),
      );
      await tester.tap(find.byTooltip('Relancer'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.byTooltip('Pause'));
      await tester.pump();
      final held = tester.widget<Slider>(find.byType(Slider)).value;
      await tester.pump(const Duration(seconds: 2));
      expect(tester.widget<Slider>(find.byType(Slider)).value, held);
      expect(find.byTooltip('Lecture'), findsOneWidget);

      await tester.tap(find.byTooltip('Lecture'));
      await tester.pumpAndSettle();
      expect(find.text('lundi 11 janvier'), findsOneWidget);
    });

    testWidgets('the progress bar goes to an evening', (tester) async {
      await tester.pumpWidget(
        moving(BarRace(frames: frames, candidates: candidatesById)),
      );

      final slider = find.byType(Slider);
      await tester.drag(slider, Offset(-tester.getSize(slider).width, 0));
      await tester.pumpAndSettle();

      expect(find.text('dimanche 10 janvier'), findsOneWidget);
      expect(find.text(percentText(600)), findsOneWidget);
      expect(tester.widget<Slider>(slider).value, 0);
      expect(find.byTooltip('Lecture'), findsOneWidget);
    });

    testWidgets('a released progress bar lands on an evening', (tester) async {
      await tester.pumpWidget(
        moving(BarRace(frames: frames, candidates: candidatesById)),
      );

      final slider = find.byType(Slider);
      await tester.drag(slider, Offset(-tester.getSize(slider).width * 0.3, 0));
      await tester.pumpAndSettle();

      expect(tester.widget<Slider>(slider).value, anyOf(0, 1));
    });

    test('a replay paces its evenings, up to fifteen seconds', () {
      expect(replayDuration(1), const Duration(milliseconds: 900));
      expect(replayDuration(2), const Duration(milliseconds: 900));
      expect(replayDuration(14), const Duration(milliseconds: 11700));
      expect(replayDuration(17), const Duration(milliseconds: 14400));
      expect(replayDuration(18), const Duration(seconds: 15));
      expect(replayDuration(400), const Duration(seconds: 15));
    });

    testWidgets('months of evenings play in fifteen seconds', (tester) async {
      await tester.pumpWidget(
        moving(BarRace(frames: months, candidates: candidatesById)),
      );

      await tester.tap(find.byTooltip('Relancer'));
      await tester.pump();
      expect(find.text(longDayText(months.first.day)), findsOneWidget);

      await tester.pump(const Duration(seconds: 14));
      expect(find.byTooltip('Pause'), findsOneWidget);

      // Done on the first frame past the fifteen seconds.
      await tester.pump(const Duration(milliseconds: 1100));
      expect(find.text(longDayText(months.last.day)), findsOneWidget);
      expect(find.byTooltip('Relancer'), findsOneWidget);
    });

    testWidgets('across months, a released progress bar lands on an evening', (
      tester,
    ) async {
      await tester.pumpWidget(
        moving(BarRace(frames: months, candidates: candidatesById)),
      );

      final slider = find.byType(Slider);
      await tester.drag(
        slider,
        Offset(-tester.getSize(slider).width * 0.37, 0),
      );
      await tester.pumpAndSettle();

      final evening = tester.widget<Slider>(slider).value * (months.length - 1);
      expect(evening, lessThan(months.length - 1));
      expect(evening, closeTo(evening.roundToDouble(), 1e-9));
      expect(
        find.text(longDayText(months[evening.round()].day)),
        findsOneWidget,
      );
    });

    testWidgets('names the evening of the progress bar', (tester) async {
      await tester.pumpWidget(
        moving(BarRace(frames: frames, candidates: candidatesById)),
      );

      final slider = tester.widget<Slider>(find.byType(Slider));
      expect(slider.semanticFormatterCallback?.call(0), 'dimanche 10 janvier');
    });

    testWidgets('every candidate gets a bar', (tester) async {
      await tester.pumpWidget(
        moving(
          BarRace(
            frames: const [
              RaceFrame(
                day: '2027-01-11',
                shares: {'alix': 500, 'basile': 300, 'camille': 200},
              ),
            ],
            candidates: candidatesById,
          ),
        ),
      );

      expect(find.byType(RaceRow), findsNWidgets(3));
      expect(find.byType(Slider), findsNothing);
    });

    testWidgets('each candidate wears their look, from the published order', (
      tester,
    ) async {
      await tester.pumpWidget(
        moving(BarRace(frames: frames, candidates: candidatesById)),
      );

      final rows = tester.widgetList<RaceRow>(find.byType(RaceRow));
      final alix = rows.firstWhere((row) => row.candidate?.id == 'alix');
      final basile = rows.firstWhere((row) => row.candidate?.id == 'basile');
      expect(alix.look.hue, lookAt(0).hue);
      expect(basile.look.hue, lookAt(1).hue);
    });

    testWidgets('a long striped bar puts the name on a white label', (
      tester,
    ) async {
      await tester.pumpWidget(
        moving(
          Center(
            child: SizedBox(
              width: 300,
              height: raceRowHeight,
              child: RaceRow(
                name: alix.name,
                candidate: alix,
                look: lookAt(14),
                share: 500,
                fill: 1,
              ),
            ),
          ),
        ),
      );

      final label = tester.widget<DecoratedBox>(
        find
            .ancestor(
              of: find.text('Alix Moreau'),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      expect((label.decoration as BoxDecoration).color, baroWhite);
    });

    testWidgets('a name on a plain bar takes the colour that reads best', (
      tester,
    ) async {
      await tester.pumpWidget(
        moving(
          Center(
            child: SizedBox(
              width: 300,
              height: raceRowHeight,
              child: RaceRow(
                name: alix.name,
                candidate: alix,
                look: lookAt(6),
                share: 500,
                fill: 1,
              ),
            ),
          ),
        ),
      );

      final name = tester.widget<Text>(find.text('Alix Moreau'));
      expect(name.style?.color, lookAt(6).ink);
    });

    testWidgets('the first two sit in the qualification zone', (tester) async {
      await tester.pumpWidget(
        moving(
          SingleChildScrollView(
            child: BarRace(
              frames: const [
                RaceFrame(
                  day: '2027-01-11',
                  shares: {'alix': 500, 'basile': 300, 'camille': 200},
                ),
              ],
              candidates: candidatesById,
            ),
          ),
        ),
      );

      expect(find.byType(QualificationZone), findsOneWidget);
      expect(find.text('Qualifiés pour le 2nd tour'), findsOneWidget);
      final line =
          tester.getTopLeft(find.byType(QualificationZone)).dy +
          raceZoneCaption +
          2 * raceRowHeight;
      expect(tester.getCenter(find.text('Basile Renard')).dy, lessThan(line));
      expect(
        tester.getCenter(find.text('Camille Aubert')).dy,
        greaterThan(line),
      );
    });

    testWidgets('two candidates need no zone', (tester) async {
      await tester.pumpWidget(
        moving(BarRace(frames: frames, candidates: candidatesById)),
      );

      expect(find.byType(QualificationZone), findsNothing);
    });

    test('a bar crossing into the zone crosses the line smoothly', () {
      expect(raceTop(0, zoneRows: 2), raceZoneCaption);
      expect(raceTop(1, zoneRows: 2), raceZoneCaption + raceRowHeight);
      expect(
        raceTop(2, zoneRows: 2),
        raceZoneCaption + 2 * raceRowHeight + raceZoneGap,
      );
      expect(
        raceTop(1.5, zoneRows: 2),
        raceZoneCaption + 1.5 * raceRowHeight + raceZoneGap / 2,
      );
      expect(raceTop(2, zoneRows: 3), raceZoneCaption + 2 * raceRowHeight);
      expect(raceTop(2, zoneRows: null), 2 * raceRowHeight);
      expect(raceHeight(3, zone: false), 3 * raceRowHeight);
      expect(
        raceHeight(3, zone: true),
        raceZoneCaption + 3 * raceRowHeight + raceZoneGap,
      );
    });

    testWidgets('a short bar puts the name after the share', (tester) async {
      await tester.pumpWidget(
        moving(
          BarRace(
            frames: const [
              RaceFrame(day: '2027-01-11', shares: {'alix': 990, 'basile': 10}),
            ],
            candidates: candidatesById,
          ),
        ),
      );

      final alix = tester.getTopLeft(find.text('Alix Moreau')).dx;
      final basile = tester.getTopLeft(find.text('Basile Renard')).dx;
      expect(basile, greaterThan(alix));
    });

    testWidgets('a new evening shows at once', (tester) async {
      await tester.pumpWidget(
        moving(
          BarRace(frames: frames.sublist(0, 1), candidates: candidatesById),
        ),
      );

      await tester.pumpWidget(
        moving(BarRace(frames: frames, candidates: candidatesById)),
      );
      await tester.pump();

      expect(find.text('lundi 11 janvier'), findsOneWidget);
    });

    testWidgets('another evening in place of the last shows at once', (
      tester,
    ) async {
      await tester.pumpWidget(
        moving(
          BarRace(frames: frames.sublist(0, 1), candidates: candidatesById),
        ),
      );

      await tester.pumpWidget(
        moving(
          BarRace(frames: frames.sublist(1), candidates: candidatesById),
        ),
      );
      await tester.pump();

      expect(find.text('lundi 11 janvier'), findsOneWidget);
    });

    testWidgets('reads the evening to a screen reader', (tester) async {
      await tester.pumpWidget(
        themed(
          Scaffold(
            body: SingleChildScrollView(
              child: BarRace(frames: frames, candidates: candidatesById),
            ),
          ),
        ),
      );

      expect(
        find.bySemanticsLabel(
          '1er tour du lundi 11 janvier : '
          'Basile Renard, ${percentText(700)} ; '
          'Alix Moreau, ${percentText(300)}. '
          'Qualifiés pour le 2nd tour : Basile Renard et Alix Moreau',
        ),
        findsOneWidget,
      );
    });

    testWidgets('without candidates, it shows nothing', (tester) async {
      await tester.pumpWidget(
        moving(const BarRace(frames: frames, candidates: {})),
      );

      expect(find.textContaining('%'), findsNothing);
    });

    testWidgets('the blank vote runs at its place, with a ballot box', (
      tester,
    ) async {
      await tester.pumpWidget(
        moving(
          SingleChildScrollView(
            child: BarRace(
              frames: const [
                RaceFrame(
                  day: '2027-01-11',
                  shares: {'alix': 500, 'basile': 300, 'camille': 100},
                  blank: 100,
                ),
              ],
              candidates: candidatesById,
            ),
          ),
        ),
      );

      final row = tester.widget<RaceRow>(
        find.ancestor(
          of: find.text('Vote blanc'),
          matching: find.byType(RaceRow),
        ),
      );
      expect(row.candidate, isNull);
      expect(row.look, blankLook);
      expect(find.byIcon(Icons.how_to_vote_outlined), findsOneWidget);
      // The blank vote never wins a tie: it comes after Camille Aubert.
      expect(
        tester.getCenter(find.text('Vote blanc')).dy,
        greaterThan(tester.getCenter(find.text('Camille Aubert')).dy),
      );
    });

    testWidgets('a tie in votes goes to the oldest, then the name', (
      tester,
    ) async {
      // As on the server, which picks the duel from the same order.
      final elder = candidate(
        'camille',
        name: 'Camille Aubert',
        birthDate: DateTime(1951, 8, 19),
      );
      await tester.pumpWidget(
        themed(
          Scaffold(
            body: SingleChildScrollView(
              child: BarRace(
                frames: const [
                  RaceFrame(
                    day: '2027-01-11',
                    shares: {'alix': 333, 'basile': 333, 'camille': 333},
                    votes: {'alix': 1, 'basile': 1, 'camille': 1},
                  ),
                ],
                candidates: {'alix': alix, 'basile': basile, 'camille': elder},
              ),
            ),
          ),
        ),
      );

      expect(
        find.bySemanticsLabel(
          RegExp('Qualifiés pour le 2nd tour : Camille Aubert et Alix Moreau'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('the votes set the order, not the rounded shares', (
      tester,
    ) async {
      await tester.pumpWidget(
        themed(
          Scaffold(
            body: SingleChildScrollView(
              child: BarRace(
                frames: const [
                  RaceFrame(
                    day: '2027-01-11',
                    // 1 vote apart out of 20 000: the same tenths.
                    shares: {'alix': 300, 'basile': 300, 'camille': 400},
                    votes: {'alix': 6000, 'basile': 6001, 'camille': 7999},
                  ),
                ],
                candidates: candidatesById,
              ),
            ),
          ),
        ),
      );

      expect(
        find.bySemanticsLabel(
          RegExp(
            'Qualifiés pour le 2nd tour : '
            'Camille Aubert et Basile Renard',
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a blank vote ahead of the second joins the zone', (
      tester,
    ) async {
      await tester.pumpWidget(
        themed(
          Scaffold(
            body: SingleChildScrollView(
              child: BarRace(
                frames: const [
                  RaceFrame(
                    day: '2027-01-11',
                    shares: {'alix': 400, 'basile': 200, 'camille': 100},
                    blank: 300,
                  ),
                ],
                candidates: candidatesById,
              ),
            ),
          ),
        ),
      );

      final zone = tester.widget<QualificationZone>(
        find.byType(QualificationZone),
      );
      expect(zone.rows, 3);
      final line =
          tester.getTopLeft(find.byType(QualificationZone)).dy +
          raceZoneCaption +
          3 * raceRowHeight;
      expect(tester.getCenter(find.text('Basile Renard')).dy, lessThan(line));
      expect(
        tester.getCenter(find.text('Camille Aubert')).dy,
        greaterThan(line),
      );
      expect(
        find.bySemanticsLabel(RegExp('Vote blanc, ${percentText(300)}')),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(
          RegExp('Qualifiés pour le 2nd tour : Alix Moreau et Basile Renard'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('without candidates, no blank vote either', (tester) async {
      await tester.pumpWidget(
        moving(
          const BarRace(
            frames: [RaceFrame(day: '2027-01-11', shares: {}, blank: 100)],
            candidates: {},
          ),
        ),
      );

      expect(find.text('Vote blanc'), findsNothing);
    });
  });
}
