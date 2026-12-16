import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/dashed_line.dart';
import 'package:votidien/ui/core/race_row.dart';
import 'package:votidien/ui/core/race_zone.dart';

import '../../helpers/fixtures.dart';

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
      raceZoneHeight + raceZoneGap + raceRowHeight,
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
            height: raceZoneHeight + raceZoneGap,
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
}
