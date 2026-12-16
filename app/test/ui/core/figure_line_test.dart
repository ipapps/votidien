import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/figure_line.dart';

import '../../helpers/fixtures.dart';

/// How far below its top a text sits on its baseline.
double baselineOf(WidgetTester tester, String text) {
  final box = tester.renderObject<RenderBox>(find.text(text));
  return box.getDryBaseline(box.constraints, TextBaseline.alphabetic) ?? 0;
}

void main() {
  Widget line({required double width}) {
    return themed(
      Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            child: const FigureLine(
              children: [
                Text('52 %', style: TextStyle(fontSize: 40)),
                Text('des votants', style: TextStyle(fontSize: 15)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('puts the figure and its words on one baseline', (
    tester,
  ) async {
    await tester.pumpWidget(line(width: 400));

    final figure = tester.getRect(find.text('52 %'));
    final words = tester.getRect(find.text('des votants'));
    expect(words.left, greaterThan(figure.right));
    expect(
      words.top + baselineOf(tester, 'des votants'),
      moreOrLessEquals(figure.top + baselineOf(tester, '52 %')),
    );
    expect(words.top, greaterThan(figure.top));
  });

  testWidgets('a narrow screen shrinks the line rather than cutting it', (
    tester,
  ) async {
    await tester.pumpWidget(line(width: 60));

    expect(tester.takeException(), isNull);
    expect(find.text('des votants'), findsOneWidget);
    expect(
      tester.getRect(find.text('des votants')).right,
      lessThanOrEqualTo(60),
    );
  });
}
