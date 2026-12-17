import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/use_cases/share_series.dart';
import 'package:votidien/ui/core/share_chart.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/fonts.dart';

void main() {
  const line = ShareSeries(candidateId: 'alix', shares: [300, null, 523]);

  group('lines', () {
    test('a candidate keeps a colour, whatever their rank', () {
      final first = chartLinesOf(
        [
          line,
          const ShareSeries(candidateId: 'basile', shares: [1]),
        ],
        candidatesById,
      );
      final second = chartLinesOf(
        [
          const ShareSeries(candidateId: 'basile', shares: [1]),
          line,
        ],
        candidatesById,
      );

      expect(first.first.color, second.last.color);
      expect(first.last.color, second.first.color);
      expect(first.first.color, isNot(first.last.color));
    });

    test('beyond seven candidates, a hue comes back dashed, then dotted', () {
      final candidates = {
        for (final index in List.generate(15, (i) => i))
          'c$index': candidate('c$index'),
      };

      final lines = chartLinesOf(
        const [
          ShareSeries(candidateId: 'c0', shares: [1]),
          ShareSeries(candidateId: 'c6', shares: [1]),
          ShareSeries(candidateId: 'c7', shares: [1]),
          ShareSeries(candidateId: 'c14', shares: [1]),
        ],
        candidates,
      );

      expect(lines[0].dash, isNull);
      expect(lines[1].dash, isNull);
      expect(lines[1].color, isNot(lines[0].color));
      expect(lines[2].dash, [6, 4]);
      expect(lines[2].color, lines[0].color);
      expect(lines[3].dash, [2, 3]);
      expect(lines[3].color, lines[0].color);
    });

    test('a candidate missing from the list is skipped', () {
      final lines = chartLinesOf(
        const [
          ShareSeries(candidateId: 'nobody', shares: [1]),
        ],
        candidatesById,
      );

      expect(lines, isEmpty);
    });
  });

  group('chart', () {
    Future<LineChartData> pump(
      WidgetTester tester,
      List<ChartLine> lines,
      List<String> labels,
    ) async {
      await tester.pumpWidget(
        themed(
          Scaffold(
            body: ShareChart(
              lines: lines,
              labels: labels,
              description: 'Une courbe',
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      return tester.widget<LineChart>(find.byType(LineChart)).data;
    }

    ChartLine chartLine({List<int>? dash, List<int?> shares = const []}) {
      return ChartLine(
        label: 'Alix',
        color: Colors.blue,
        dash: dash,
        shares: shares,
      );
    }

    testWidgets('a screen reader hears its description, not its drawing', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pump(
        tester,
        [
          chartLine(shares: const [100, 200]),
        ],
        ['a', 'b'],
      );

      expect(find.bySemanticsLabel('Une courbe'), findsOneWidget);
      expect(
        tester.getSemantics(find.byType(ShareChart)),
        isSemantics(label: 'Une courbe'),
      );
      expect(find.bySemanticsLabel('a'), findsNothing);
      semantics.dispose();
    });

    testWidgets('stops above the highest share', (tester) async {
      final data = await pump(
        tester,
        [
          chartLine(shares: const [300, null, 523]),
        ],
        const ['a', 'b', 'c'],
      );

      expect(data.minY, 0);
      expect(data.maxY, 600);
    });

    testWidgets('a missing day cuts the line', (tester) async {
      final data = await pump(
        tester,
        [
          chartLine(shares: const [300, null, 523]),
        ],
        const ['a', 'b', 'c'],
      );

      final spots = data.lineBarsData.single.spots;
      expect(spots[0], const FlSpot(0, 300));
      expect(spots[1].isNull(), isTrue);
      expect(spots[2], const FlSpot(2, 523));
    });

    testWidgets('a single day shows a point', (tester) async {
      final data = await pump(
        tester,
        [
          chartLine(shares: const [300]),
        ],
        const ['a'],
      );

      expect(data.lineBarsData.single.dotData.show, isTrue);
    });

    testWidgets('several days show a line alone', (tester) async {
      final data = await pump(
        tester,
        [
          chartLine(dash: const [6, 4], shares: const [300, 400]),
        ],
        const ['a', 'b'],
      );

      final bar = data.lineBarsData.single;
      expect(bar.dotData.show, isFalse);
      expect(bar.dashArray, isNotNull);
    });

    testWidgets('a tooltip gives the name and the share', (tester) async {
      final data = await pump(
        tester,
        [
          chartLine(shares: const [300, 400]),
        ],
        const ['a', 'b'],
      );
      final tooltip = data.lineTouchData.touchTooltipData;
      final bar = data.lineBarsData.single;
      final spot = LineBarSpot(bar, 0, bar.spots.first);

      final [item] = tooltip.getTooltipItems([spot]);

      expect(item?.text, 'Alix 30,0 %');
      expect(tooltip.getTooltipColor(spot), isA<Color>());
    });

    testWidgets('the grid is one hairline, every ten percent', (tester) async {
      final data = await pump(
        tester,
        [
          chartLine(shares: const [300, 400]),
        ],
        const ['a', 'b'],
      );

      final grid = data.gridData.getDrawingHorizontalLine(100);

      expect(data.gridData.horizontalInterval, 100);
      expect(grid.strokeWidth, 1);
    });

    testWidgets('the axes read in percent and in days', (tester) async {
      await pump(
        tester,
        [
          chartLine(shares: const [300, 400]),
        ],
        const ['premier', 'dernier'],
      );

      expect(find.text('premier'), findsOneWidget);
      expect(find.text('30 %'), findsOneWidget);
    });

    testWidgets('no label at the far end of an axis', (tester) async {
      await pump(
        tester,
        [
          chartLine(shares: const [300, 400]),
        ],
        const ['premier', 'dernier'],
      );

      expect(find.text('40 %'), findsOneWidget);
      expect(find.text('50 %'), findsNothing);
      expect(find.text('dernier'), findsNothing);
    });

    testWidgets('no frame and no vertical line around the curves', (
      tester,
    ) async {
      final data = await pump(
        tester,
        [
          chartLine(shares: const [300, 400]),
        ],
        const ['a', 'b'],
      );

      expect(data.borderData.show, isFalse);
      expect(data.gridData.drawVerticalLine, isFalse);
      expect(data.gridData.drawHorizontalLine, isTrue);
    });

    testWidgets('a tooltip stays inside the chart', (tester) async {
      final data = await pump(
        tester,
        [
          chartLine(shares: const [300, 400]),
        ],
        const ['a', 'b'],
      );

      final tooltip = data.lineTouchData.touchTooltipData;
      expect(tooltip.fitInsideHorizontally, isTrue);
      expect(tooltip.fitInsideVertically, isTrue);
    });

    testWidgets('a line has round ends and round turns', (tester) async {
      final data = await pump(
        tester,
        [
          chartLine(shares: const [300, 400, 350]),
        ],
        const ['a', 'b', 'c'],
      );

      final bar = data.lineBarsData.single;
      expect(bar.isStrokeCapRound, isTrue);
      expect(bar.isStrokeJoinRound, isTrue);
    });
  });

  testWidgets('the legend names each line', (tester) async {
    await tester.pumpWidget(
      themed(
        const Scaffold(
          body: ChartLegend(
            lines: [
              ChartLine(
                label: 'Alix',
                color: Colors.blue,
                dash: null,
                shares: [],
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Alix'), findsOneWidget);
  });

  group('with a large text', () {
    setUpAll(loadRealFonts);

    /// A fortnight of dates, as the sheet of a candidate shows them.
    final fortnight = [
      for (var day = 1; day <= 14; day++)
        '${day.toString().padLeft(2, '0')}/01',
    ];

    Future<void> chartAt(
      WidgetTester tester, {
      required double width,
      required double textScale,
    }) async {
      tester.view
        ..physicalSize = Size(width, 800)
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        themed(
          Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: ShareChart(
                lines: const [
                  ChartLine(
                    label: 'Alix',
                    color: Colors.blue,
                    dash: null,
                    shares: [
                      312,
                      287,
                      345,
                      298,
                      321,
                      334,
                      301,
                      289,
                      315,
                      342,
                      308,
                      296,
                      327,
                      319,
                    ],
                  ),
                ],
                labels: fortnight,
                description: 'Une courbe',
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
    }

    List<Rect> dates(WidgetTester tester) {
      return [
        for (final element in find.textContaining('/01').evaluate())
          tester.getRect(find.byWidget(element.widget)),
      ];
    }

    testWidgets('keeps its sizes at the usual text size', (tester) async {
      await chartAt(tester, width: 375, textScale: 1);

      final titles = tester
          .widget<LineChart>(find.byType(LineChart))
          .data
          .titlesData;
      expect(titles.leftTitles.sideTitles.reservedSize, 44);
      // Room for a date and the space over it, and the curves keep 194.
      final bottom = titles.bottomTitles.sideTitles.reservedSize;
      expect(
        bottom,
        greaterThanOrEqualTo(tester.getSize(find.text('01/01')).height + 8),
      );
      expect(tester.getSize(find.byType(ShareChart)).height, 194 + bottom);
      expect(dates(tester), hasLength(4));
    });

    testWidgets('makes room for its labels, whole and inside it', (
      tester,
    ) async {
      await chartAt(tester, width: 375, textScale: 2);

      final chart = tester.getRect(find.byType(ShareChart));
      expect(chart.height, greaterThan(220));
      final percent = tester.getRect(find.text('30\u00A0%'));
      // One line of 26 points, not two.
      expect(percent.height, lessThan(26 * 1.5));
      expect(percent.left, greaterThanOrEqualTo(chart.left));
      final boxes = dates(tester);
      for (final box in boxes) {
        expect(box.bottom, lessThanOrEqualTo(chart.bottom));
        expect(box.left, greaterThanOrEqualTo(chart.left));
        expect(box.right, lessThanOrEqualTo(chart.right));
        expect(box.overlaps(percent), isFalse);
      }
      for (final (index, box) in boxes.indexed.skip(1)) {
        expect(box.left, greaterThan(boxes[index - 1].right));
      }
    });

    testWidgets('shows fewer dates when four no longer fit', (tester) async {
      await chartAt(tester, width: 260, textScale: 2);

      final boxes = dates(tester);
      expect(boxes.length, lessThan(4));
      for (final (index, box) in boxes.indexed.skip(1)) {
        expect(box.left, greaterThan(boxes[index - 1].right));
      }
    });
  });
}
