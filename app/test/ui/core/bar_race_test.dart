import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/bar_race.dart';
import 'package:votidien/ui/core/candidate_looks.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/race_row.dart';
import 'package:votidien/ui/core/race_timeline.dart';
import 'package:votidien/ui/core/race_zone.dart';

import '../../helpers/fixtures.dart';

/// Alix ahead, then the blank vote, then Basile and Camille.
const blankSecond = RaceFrame(
  day: '2027-01-11',
  shares: {'alix': 400, 'basile': 200, 'camille': 100},
  blank: 300,
);

void main() {
  Widget race(List<RaceFrame> frames) {
    return themed(
      Scaffold(
        body: SingleChildScrollView(
          child: BarRace(frames: frames, candidates: candidatesById),
        ),
      ),
    );
  }

  /// What a screen reader hears of an evening, in the order of the bars.
  String reading(List<(String, int)> bars, String qualified) {
    final read = [
      for (final (name, share) in bars) '$name, ${percentText(share)}',
    ];
    return '1er tour du lundi 11 janvier : ${read.join(' ; ')}. '
        'Qualifiés pour le 2nd tour : $qualified';
  }

  RaceRow rowOf(WidgetTester tester, String name) {
    return tester.widget<RaceRow>(
      find.ancestor(of: find.text(name), matching: find.byType(RaceRow)),
    );
  }

  group('the order', () {
    testWidgets('follows the shares, the blank vote at its place', (
      tester,
    ) async {
      await tester.pumpWidget(race(const [blankSecond]));

      expect(
        find.bySemanticsLabel(
          reading([
            ('Alix Moreau', 400),
            ('Vote blanc', 300),
            ('Basile Renard', 200),
            ('Camille Aubert', 100),
          ], 'Alix Moreau et Basile Renard'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a tie goes to the name, and the blank vote never wins one', (
      tester,
    ) async {
      await tester.pumpWidget(
        race(const [
          RaceFrame(
            day: '2027-01-11',
            shares: {'camille': 200, 'alix': 200, 'basile': 100},
            blank: 100,
          ),
        ]),
      );

      expect(
        find.bySemanticsLabel(
          reading([
            ('Alix Moreau', 200),
            ('Camille Aubert', 200),
            ('Basile Renard', 100),
            ('Vote blanc', 100),
          ], 'Alix Moreau et Camille Aubert'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('the votes set it, not the rounded shares', (tester) async {
      await tester.pumpWidget(
        race(const [
          RaceFrame(
            day: '2027-01-11',
            // 1 vote apart out of 20 000: the same tenths.
            shares: {'alix': 300, 'basile': 300, 'camille': 400},
            votes: {'alix': 6000, 'basile': 6001, 'camille': 7999},
          ),
        ]),
      );

      expect(
        find.bySemanticsLabel(
          reading([
            ('Camille Aubert', 400),
            ('Basile Renard', 300),
            ('Alix Moreau', 300),
          ], 'Camille Aubert et Basile Renard'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('is the one of the last evening', (tester) async {
      await tester.pumpWidget(
        race(const [
          RaceFrame(day: '2027-01-10', shares: {'alix': 600, 'basile': 400}),
          RaceFrame(day: '2027-01-11', shares: {'alix': 300, 'basile': 700}),
        ]),
      );

      expect(
        find.bySemanticsLabel(
          reading([
            ('Basile Renard', 700),
            ('Alix Moreau', 300),
          ], 'Basile Renard et Alix Moreau'),
        ),
        findsOneWidget,
      );
    });
  });

  group('the qualification zone', () {
    testWidgets('holds the first two', (tester) async {
      await tester.pumpWidget(
        race(const [
          RaceFrame(
            day: '2027-01-11',
            shares: {'alix': 400, 'basile': 300, 'camille': 100},
            blank: 200,
          ),
        ]),
      );

      final zone = tester.widget<QualificationZone>(
        find.byType(QualificationZone),
      );
      expect(zone.rows, raceQualified);
    });

    testWidgets('takes in a blank vote ahead of one of them', (tester) async {
      await tester.pumpWidget(race(const [blankSecond]));

      final zone = tester.widget<QualificationZone>(
        find.byType(QualificationZone),
      );
      expect(zone.rows, raceQualified + 1);
    });

    testWidgets('is not needed with two candidates', (tester) async {
      await tester.pumpWidget(
        race(const [
          RaceFrame(
            day: '2027-01-11',
            shares: {'alix': 600, 'basile': 300},
            blank: 100,
          ),
        ]),
      );

      expect(find.text('Alix Moreau'), findsOneWidget);
      expect(find.byType(QualificationZone), findsNothing);
    });
  });

  group('the bars', () {
    testWidgets('the leader fills its bar, the others in proportion', (
      tester,
    ) async {
      await tester.pumpWidget(
        race(const [
          RaceFrame(day: '2027-01-11', shares: {'alix': 600, 'basile': 300}),
        ]),
      );

      expect(rowOf(tester, 'Alix Moreau').fill, 1);
      expect(rowOf(tester, 'Basile Renard').fill, 0.5);
    });

    testWidgets('an evening without votes leaves every bar empty', (
      tester,
    ) async {
      await tester.pumpWidget(
        race(const [
          RaceFrame(day: '2027-01-11', shares: {'alix': 0, 'basile': 0}),
        ]),
      );

      expect(rowOf(tester, 'Alix Moreau').fill, 0);
      expect(rowOf(tester, 'Basile Renard').fill, 0);
    });

    testWidgets('each wears its look, and the blank vote its own', (
      tester,
    ) async {
      await tester.pumpWidget(race(const [blankSecond]));

      final looks = looksOf(candidatesById.keys);
      for (final (name, id) in [
        ('Alix Moreau', 'alix'),
        ('Basile Renard', 'basile'),
        ('Camille Aubert', 'camille'),
      ]) {
        final row = rowOf(tester, name);
        expect(row.candidate?.id, id);
        expect(row.look.hue, looks[id]?.hue, reason: name);
        expect(row.look.fill, looks[id]?.fill, reason: name);
      }
      final blank = rowOf(tester, 'Vote blanc');
      expect(blank.candidate, isNull);
      expect(blank.look, same(blankLook));
      expect(blank.share, 300);
    });

    testWidgets('a candidate missing from the list is left out', (
      tester,
    ) async {
      await tester.pumpWidget(
        race(const [
          RaceFrame(
            day: '2027-01-11',
            shares: {'alix': 600, 'basile': 300, 'zoe': 100},
          ),
        ]),
      );

      expect(find.byType(RaceRow), findsNWidgets(2));
    });
  });

  group('the blank vote', () {
    testWidgets('stays out when nobody voted blank', (tester) async {
      await tester.pumpWidget(
        race(const [
          RaceFrame(day: '2027-01-10', shares: {'alix': 600, 'basile': 400}),
          RaceFrame(day: '2027-01-11', shares: {'alix': 300, 'basile': 700}),
        ]),
      );

      expect(find.text('Vote blanc'), findsNothing);
      expect(find.byType(RaceRow), findsNWidgets(2));
    });

    testWidgets('runs every evening once one evening had it', (tester) async {
      await tester.pumpWidget(
        race(const [
          RaceFrame(day: '2027-01-10', shares: {'alix': 600, 'basile': 400}),
          RaceFrame(
            day: '2027-01-11',
            shares: {'alix': 300, 'basile': 700},
            blank: 100,
          ),
        ]),
      );

      expect(find.text('Vote blanc'), findsOneWidget);
    });
  });

  testWidgets('the timeline names the evening and its voters', (
    tester,
  ) async {
    await tester.pumpWidget(
      race(const [
        RaceFrame(day: '2027-01-10', shares: {'alix': 600, 'basile': 400}),
        RaceFrame(
          day: '2027-01-11',
          shares: {'alix': 300, 'basile': 700},
          voters: 1504,
        ),
      ]),
    );

    expect(find.text('lundi 11 janvier'), findsOneWidget);
    expect(tester.widget<VotersCount>(find.byType(VotersCount)).voters, 1504);
  });

  group('shows nothing', () {
    testWidgets('without any evening', (tester) async {
      await tester.pumpWidget(race(const []));

      expect(find.byType(RaceTimeline), findsNothing);
    });

    testWidgets('without any known candidate, not even the blank vote', (
      tester,
    ) async {
      await tester.pumpWidget(
        race(const [
          RaceFrame(day: '2027-01-11', shares: {'zoe': 500}, blank: 100),
        ]),
      );

      expect(find.byType(RaceTimeline), findsNothing);
      expect(find.text('Vote blanc'), findsNothing);
    });
  });
}
