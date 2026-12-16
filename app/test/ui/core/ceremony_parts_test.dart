import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/ceremony_parts.dart';
import 'package:votidien/ui/core/one_line_name.dart';

import '../../helpers/fixtures.dart';

void main() {
  Widget screen(Widget child) => themed(Scaffold(body: Center(child: child)));

  CustomPainter painterOf(WidgetTester tester, Type part) {
    return tester
        .widget<CustomPaint>(
          find.descendant(
            of: find.byType(part),
            matching: find.byType(CustomPaint),
          ),
        )
        .painter!;
  }

  group('the ballot', () {
    testWidgets('carries the name in large letters', (tester) async {
      await tester.pumpWidget(
        screen(const CeremonyBallot(name: 'Alix Moreau')),
      );

      expect(find.byType(TwoLineName), findsOneWidget);
      expect(find.text('Alix'), findsOneWidget);
      expect(find.text('Moreau'), findsOneWidget);
    });

    testWidgets('a blank vote has a blank ballot', (tester) async {
      await tester.pumpWidget(screen(const CeremonyBallot(name: null)));

      expect(find.byType(CeremonyBallot), findsOneWidget);
      expect(find.byType(Text), findsNothing);
    });
  });

  group('the envelope', () {
    testWidgets('has a back behind the ballot', (tester) async {
      await tester.pumpWidget(screen(const EnvelopeBack()));

      expect(find.byType(EnvelopeBack), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('has a front with its two folds', (tester) async {
      await tester.pumpWidget(screen(const EnvelopeFront()));

      expect(
        find.descendant(
          of: find.byType(EnvelopeFront),
          matching: find.byType(CustomPaint),
        ),
        paints
          ..rrect()
          ..line()
          ..line(),
      );
    });

    testWidgets('a front is never painted again', (tester) async {
      await tester.pumpWidget(screen(const EnvelopeFront()));

      final painter = painterOf(tester, EnvelopeFront);
      expect(painter.shouldRepaint(painter), isFalse);
    });

    testWidgets('has a flap shaped like a point', (tester) async {
      await tester.pumpWidget(screen(const EnvelopeFlap(closing: 1)));

      expect(
        find.descendant(
          of: find.byType(EnvelopeFlap),
          matching: find.byType(CustomPaint),
        ),
        paints..path(),
      );
    });

    testWidgets('a flap is never painted again', (tester) async {
      await tester.pumpWidget(screen(const EnvelopeFlap(closing: 1)));

      final painter = painterOf(tester, EnvelopeFlap);
      expect(painter.shouldRepaint(painter), isFalse);
    });

    testWidgets('the flap folds as far as it is closed', (tester) async {
      await tester.pumpWidget(screen(const EnvelopeFlap(closing: -0.5)));

      final fold = tester.widget<Transform>(
        find.descendant(
          of: find.byType(EnvelopeFlap),
          matching: find.byType(Transform),
        ),
      );
      expect(fold.transform.entry(1, 1), -0.5);
    });
  });

  group('the ballot box', () {
    testWidgets('pops its counter up as the vote is counted', (tester) async {
      await tester.pumpWidget(screen(const CeremonyBox(counted: 0.5)));

      expect(find.text('+1'), findsOneWidget);
      final counter = tester.widget<Transform>(
        find.ancestor(of: find.text('+1'), matching: find.byType(Transform)),
      );
      expect(counter.transform.entry(0, 0), 0.5);
    });
  });

  testWidgets('the stamp says that the person voted', (tester) async {
    await tester.pumpWidget(screen(const CeremonyStamp(size: 40)));

    expect(find.text('A voté'), findsOneWidget);
  });
}
