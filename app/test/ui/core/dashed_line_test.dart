import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/dashed_line.dart';
import 'package:votidien/ui/core/theme.dart';

import '../../helpers/fixtures.dart';

void main() {
  Finder painted() {
    return find.descendant(
      of: find.byType(DashedLine),
      matching: find.byType(CustomPaint),
    );
  }

  testWidgets('spans the whole width', (tester) async {
    await tester.pumpWidget(themed(const Scaffold(body: DashedLine())));

    expect(
      tester.getSize(find.byType(DashedLine)).width,
      tester.getSize(find.byType(Scaffold)).width,
    );
  });

  testWidgets('draws its dashes in the light blue', (tester) async {
    await tester.pumpWidget(themed(const Scaffold(body: DashedLine())));

    expect(
      painted(),
      paints
        ..line(color: baroBlueLight)
        ..line(color: baroBlueLight),
    );
  });

  testWidgets('is never painted again', (tester) async {
    await tester.pumpWidget(themed(const Scaffold(body: DashedLine())));

    final painter = tester.widget<CustomPaint>(painted()).painter!;
    expect(painter.shouldRepaint(painter), isFalse);
  });
}
