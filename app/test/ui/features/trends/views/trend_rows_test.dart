import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/shifts.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/portrait.dart';
import 'package:votidien/ui/core/text_scaling.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/features/trends/views/trend_rows.dart';

import '../../../../helpers/fixtures.dart';

void main() {
  Future<void> pumpRow(WidgetTester tester, Widget row) {
    return tester.pumpWidget(
      themed(Scaffold(body: Column(children: [row]))),
    );
  }

  testWidgets('a row shows what it is about, its context and its figure', (
    tester,
  ) async {
    await pumpRow(
      tester,
      const TrendRow(
        title: 'Record',
        detail: 'Votants du samedi 9 janvier',
        value: '1 512',
      ),
    );

    expect(find.text('Record'), findsOneWidget);
    expect(find.text('Votants du samedi 9 janvier'), findsOneWidget);
    expect(find.text('1 512'), findsOneWidget);
    expect(find.byType(Portrait), findsNothing);
  });

  testWidgets('a row about a candidate shows the portrait and the name', (
    tester,
  ) async {
    await pumpRow(
      tester,
      TrendRow.candidate(
        candidate: alix,
        detail: 'soirées gagnées sur 10',
        value: '7',
      ),
    );

    expect(find.byType(Portrait), findsOneWidget);
    expect(find.text('Alix Moreau'), findsOneWidget);
    expect(find.text('soirées gagnées sur 10'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
  });

  testWidgets('a label names its indicator', (tester) async {
    await pumpRow(tester, const TrendLabel('Participation'));

    expect(find.text('Participation'), findsOneWidget);
  });

  testWidgets('a note says its sentence', (tester) async {
    await pumpRow(tester, const TrendNote('Pas encore de 1er tour.'));

    expect(find.text('Pas encore de 1er tour.'), findsOneWidget);
  });

  testWidgets('a flow goes from one portrait to the other', (tester) async {
    await pumpRow(
      tester,
      FlowRow(flow: voterFlow, from: alix, to: basile),
    );

    expect(find.text('Alix Moreau vers Basile Renard'), findsOneWidget);
    expect(find.text(votersText(12)), findsOneWidget);
    expect(find.text(percentText(120)), findsOneWidget);
    expect(find.byType(Portrait), findsNWidgets(2));
    expect(find.byIcon(Icons.arrow_forward), findsOneWidget);
  });

  testWidgets('voters who stayed are named so', (tester) async {
    const stayed = VoterFlow(
      fromId: 'basile',
      toId: 'basile',
      voters: 40,
      shareTenths: 800,
    );

    await pumpRow(
      tester,
      FlowRow(flow: stayed, from: basile, to: basile),
    );

    expect(find.text('Basile Renard, sans changement'), findsOneWidget);
    expect(find.textContaining('vers'), findsNothing);
    expect(find.text(percentText(800)), findsOneWidget);
  });

  testWidgets('the loyalty counts the voters who never changed', (
    tester,
  ) async {
    const loyalty = Loyalty(
      candidateId: 'alix',
      loyal: 30,
      voters: 40,
      shareTenths: 750,
    );

    await pumpRow(
      tester,
      LoyaltyRow(loyalty: loyalty, candidate: alix),
    );

    expect(find.byType(Portrait), findsOneWidget);
    expect(find.text('Alix Moreau'), findsOneWidget);
    expect(find.text('30 sur ${votersText(40)}'), findsOneWidget);
    expect(find.text(percentText(750)), findsOneWidget);
  });

  group('a row without room for its text', () {
    Future<void> pumpAt(
      WidgetTester tester,
      Widget row, {
      required double width,
      double textScale = 1,
    }) async {
      tester.view
        ..physicalSize = Size(width, 1000)
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpRow(tester, row);
    }

    final flow = FlowRow(flow: voterFlow, from: alix, to: basile);
    const title = 'Alix Moreau vers Basile Renard';

    testWidgets('keeps one line while the text has room', (tester) async {
      // The square letters of the tests are wide: 600 leaves room.
      await pumpAt(tester, flow, width: 600);

      final photo = tester.getRect(find.byType(Portrait).first);
      expect(tester.getTopLeft(find.text(title)).dx, greaterThan(photo.right));
      expect(tester.getSize(find.byType(Portrait).first).width, 44);
    });

    testWidgets('keeps one line while the text has just the room', (
      tester,
    ) async {
      late BuildContext context;
      await pumpRow(
        tester,
        Builder(
          builder: (inside) {
            context = inside;
            return const SizedBox();
          },
        ),
      );
      double width(String text, TextStyle style) {
        return textSize(context, text, style).width;
      }

      // Two photos, the arrow and two gaps, the widest figure, and the
      // shortest end of a flow.
      final room =
          2 * 44 +
          18 +
          12 +
          8 +
          width(percentText(999), displayStyle(22)) +
          width('sans changement', bodyStyle(15, weight: FontWeight.w700));

      expect(trendRowsStacked(context, room), isFalse);
      expect(trendRowsStacked(context, room - 1), isTrue);
    });

    testWidgets('puts its text under the photos and the figure', (
      tester,
    ) async {
      await pumpAt(tester, flow, width: 600, textScale: 2);

      expect(tester.takeException(), isNull);
      final photos = tester.getRect(find.byType(Portrait).first);
      final text = tester.getRect(find.text(title));
      expect(text.top, greaterThanOrEqualTo(photos.bottom));
      expect(text.left, photos.left);
      expect(
        tester.getCenter(find.text(percentText(120))).dy,
        closeTo(photos.center.dy, 1),
      );
      expect(
        tester.getTopRight(find.text(percentText(120))).dx,
        tester.getTopRight(find.byType(TrendRow)).dx,
      );
    });

    testWidgets('grows its photos and the arrow with the text', (
      tester,
    ) async {
      await pumpAt(tester, flow, width: 600, textScale: 2);

      for (final photo in tester.widgetList<Portrait>(find.byType(Portrait))) {
        expect(photo.size, 88);
      }
      expect(
        tester.widget<Icon>(find.byIcon(Icons.arrow_forward)).size,
        36,
      );
    });

    testWidgets('a row without a photo puts its figure first too', (
      tester,
    ) async {
      await pumpAt(
        tester,
        const TrendRow(title: 'Record', detail: 'Votants', value: '1 512'),
        width: 600,
        textScale: 2,
      );

      expect(
        tester.getTopLeft(find.text('Record')).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(find.text('1 512')).dy),
      );
    });

    testWidgets('the rows of a screen change together', (tester) async {
      await pumpAt(
        tester,
        Column(
          children: [
            flow,
            TrendRow.candidate(
              candidate: alix,
              detail: 'Votants',
              value: '1',
            ),
          ],
        ),
        width: 600,
        textScale: 2,
      );

      // Even the row with a single photo and a short figure, which would
      // hold on one line.
      expect(
        tester.getTopLeft(find.text('Votants')).dy,
        greaterThan(tester.getBottomLeft(find.byType(Portrait).last).dy),
      );
    });
  });
}
