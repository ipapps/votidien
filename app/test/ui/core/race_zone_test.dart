import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/dashed_line.dart';
import 'package:votidien/ui/core/race_zone.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/fonts.dart';

void main() {
  test('without a zone, the bars follow one another', () {
    expect(raceTop(0, zoneRows: null), 0);
    expect(raceTop(2, zoneRows: null), 2 * raceRowHeight);
    expect(raceHeight(3, zone: false), 3 * raceRowHeight);
  });

  test('a zone pushes the bars under its caption and past its line', () {
    expect(raceTop(0, zoneRows: 2), raceZoneCaption);
    expect(raceTop(1, zoneRows: 2), raceZoneCaption + raceRowHeight);
    expect(
      raceTop(2, zoneRows: 2),
      raceZoneCaption + 2 * raceRowHeight + raceZoneGap,
    );
    expect(
      raceHeight(3, zone: true),
      raceZoneCaption + 3 * raceRowHeight + raceZoneGap,
    );
  });

  test('a bar crossing the line crosses it smoothly', () {
    expect(
      raceTop(1.5, zoneRows: 2),
      raceZoneCaption + 1.5 * raceRowHeight + raceZoneGap / 2,
    );
    expect(raceTop(2, zoneRows: 3), raceZoneCaption + 2 * raceRowHeight);
  });

  testWidgets('the zone names itself and ends on a dashed line', (
    tester,
  ) async {
    await tester.pumpWidget(
      themed(
        const Scaffold(
          body: SizedBox(
            height: raceZoneCaption + 2 * raceRowHeight + raceZoneGap,
            child: QualificationZone(rows: 2),
          ),
        ),
      ),
    );

    expect(find.text('Qualifiés pour le 2nd tour'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byType(DashedLine)).dy,
      greaterThan(
        tester.getBottomLeft(find.text('Qualifiés pour le 2nd tour')).dy,
      ),
    );
  });

  testWidgets('a zone of three bars puts its line lower', (tester) async {
    Future<double> lineOf(double rows) async {
      await tester.pumpWidget(
        themed(
          Scaffold(
            body: SizedBox(
              height: raceHeight(4, zone: true),
              child: QualificationZone(rows: rows),
            ),
          ),
        ),
      );
      return tester.getTopLeft(find.byType(DashedLine)).dy;
    }

    final two = await lineOf(2);

    expect(await lineOf(3), two + raceRowHeight);
  });

  // Last, since the real letters stay loaded for what follows.
  group('the sizes', () {
    setUpAll(loadRealFonts);

    Future<RaceSizes> sizesAt(
      WidgetTester tester,
      double textScale, {
      double width = 2000,
    }) async {
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      late RaceSizes sizes;
      await tester.pumpWidget(
        themed(
          Builder(
            builder: (context) {
              sizes = RaceSizes.of(context, width: width);
              return const SizedBox();
            },
          ),
        ),
      );
      return sizes;
    }

    testWidgets('at the usual text size, the race keeps its sizes', (
      tester,
    ) async {
      final sizes = await sizesAt(tester, 1);

      expect(sizes.barLine, 34);
      expect(sizes.bar, 28);
      expect(sizes.photo, 32);
      expect(sizes.value, 64);
      expect(sizes.caption, 24);
      expect(sizes.row, 34);
    });

    testWidgets('a large text grows the line of a bar with its share', (
      tester,
    ) async {
      final sizes = await sizesAt(tester, 2);

      // The share, 18 points on lines of 1.15, takes twice as much.
      expect(sizes.barLine, closeTo(34 + 18 * 1.15, 1));
      expect(sizes.bar, sizes.barLine - 6);
      expect(sizes.photo, sizes.barLine - 2);
      expect(sizes.value, greaterThan(64));
    });

    testWidgets('the caption of the zone grows with its lines', (tester) async {
      final usual = await sizesAt(tester, 1, width: 300);
      final oneLine = await sizesAt(tester, 2);
      final twoLines = await sizesAt(tester, 2, width: 300);

      expect(usual.caption, 24);
      expect(oneLine.caption, greaterThan(24 + 10));
      expect(twoLines.caption, greaterThan(oneLine.caption + 20));
    });

    testWidgets('names above their bars add a line to every row', (
      tester,
    ) async {
      final sizes = await sizesAt(tester, 2);
      final above = sizes.withNamesAbove();

      expect(sizes.namesAbove, isFalse);
      expect(above.namesAbove, isTrue);
      expect(above.nameLine, greaterThan(30));
      expect(above.row, sizes.barLine + above.nameLine);
      expect(above.barLine, sizes.barLine);
      expect(above.value, sizes.value);
      expect(above.caption, sizes.caption);
    });

    group('a name on the line of its bar', () {
      // Usual sizes, and shares 40 wide. A full bar is 300 − 16 − 6 − 64 = 214
      // long. A name fits in a bar 40 longer than itself, or after the share
      // when 16 + 6 + 40 + 10 = 72 more leave room for it.
      const sizes = RaceSizes();
      const width = 300.0;

      bool fits(double name, double shortest, double longest) {
        return nameFitsLine(
          nameWidth: name,
          shareWidth: 40,
          width: width,
          shortest: shortest,
          longest: longest,
          sizes: sizes,
        );
      }

      test('fits whatever the bar when short enough', () {
        expect(fits(60, 0, 1), isTrue);
      });

      test('fits in a bar that stays long', () {
        // The bar runs from 0.9 × 214 = 192.6.
        expect(fits(152, 0.9, 1), isTrue);
        expect(fits(153, 0.9, 1), isFalse);
      });

      test('fits after the share of a bar that stays short', () {
        // The bar runs up to 0.1 × 214 = 21.4: 300 − 72 − 21.4 = 206.6 after.
        expect(fits(206, 0, 0.1), isTrue);
        expect(fits(207, 0, 0.1), isFalse);
      });

      test(
        'is cut by a bar that crosses the lengths where it fits nowhere',
        () {
          // A name of 120 fits nowhere on a bar between 108 and 160 long.
          expect(fits(120, 0.3, 0.7), isFalse);
          expect(fits(120, 0.3, 0.35), isTrue);
          expect(fits(120, 0.95, 1), isTrue);
        },
      );

      test(
        'fits at every length when one place ends where the other starts',
        () {
          // 94 + 40 = 134 = 300 − 72 − 94: no length lies between.
          expect(fits(94, 0, 1), isTrue);
        },
      );

      test('fits in a bar just as long as it needs', () {
        // 0.75 × 214 = 160.5 = 120.5 + 40.
        expect(fits(120.5, 0.75, 1), isTrue);
      });

      test('fits after the share of a bar just as short as it needs', () {
        // 0.5 × 214 = 107 = 300 − 72 − 121.
        expect(fits(121, 0, 0.5), isTrue);
      });
    });
  });
}
