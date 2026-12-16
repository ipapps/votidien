import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/day_strip.dart';
import 'package:votidien/ui/core/pills.dart';
import 'package:votidien/ui/core/theme.dart';

import '../../helpers/fixtures.dart';

const first = DaySegment(
  round: 1,
  opens: '08:00',
  closes: '18:00',
  step: RoundStep.live,
);

DaySegment second(RoundStep step) {
  return DaySegment(round: 2, opens: '18:00', closes: '20:00', step: step);
}

void main() {
  final now = DateTime(2027, 1, 12, 10);

  group('the progress of a round', () {
    test('a live round is measured back from its deadline', () {
      expect(
        progressOf(first, DateTime(2027, 1, 12, 18), now),
        closeTo(.2, 1e-9),
      );
      expect(
        progressOf(first, DateTime(2027, 1, 12, 13), now),
        closeTo(.7, 1e-9),
      );
    });

    test('it stays between the two ends', () {
      expect(progressOf(first, DateTime(2027, 1, 12, 9), now), 1);
      expect(progressOf(first, DateTime(2027, 1, 13, 9), now), 0);
    });

    test('a round over is full, a round to come is empty', () {
      expect(progressOf(second(RoundStep.done), null, now), 1);
      expect(progressOf(second(RoundStep.coming), null, now), 0);
    });

    test('without a deadline or with odd hours, it starts at zero', () {
      expect(progressOf(first, null, now), 0);
      const odd = DaySegment(
        round: 1,
        opens: 'huit',
        closes: '18:00',
        step: RoundStep.live,
      );
      expect(progressOf(odd, DateTime(2027, 1, 12, 18), now), closeTo(0, 1));
      const empty = DaySegment(
        round: 1,
        opens: '18:00',
        closes: '18:00',
        step: RoundStep.live,
      );
      expect(progressOf(empty, DateTime(2027, 1, 12, 18), now), 0);
      expect(progressOf(empty, DateTime(2027, 1, 12, 9), now), 0);
    });
  });

  group('the strip', () {
    Future<void> pump(WidgetTester tester, List<DaySegment> segments) {
      return tester.pumpWidget(
        themed(
          Scaffold(
            backgroundColor: const Color(0xFF002395),
            body: DayStrip(
              segments: segments,
              deadline: DateTime(2027, 1, 12, 18),
              now: () => now,
            ),
          ),
        ),
      );
    }

    testWidgets('names the rounds and the hours of the day', (tester) async {
      await pump(tester, [first, second(RoundStep.coming)]);

      expect(find.text('1er tour'), findsOneWidget);
      expect(find.text('2nd tour'), findsOneWidget);
      expect(find.text('8h'), findsOneWidget);
      expect(find.text('18h'), findsOneWidget);
      expect(find.text('20h'), findsOneWidget);
    });

    testWidgets('marks the moment only on the live round', (tester) async {
      await pump(tester, [first, second(RoundStep.coming)]);
      expect(find.byType(LiveDot), findsOneWidget);

      await pump(tester, [
        const DaySegment(
          round: 1,
          opens: '08:00',
          closes: '18:00',
          step: RoundStep.done,
        ),
        second(RoundStep.done),
      ]);
      expect(find.byType(LiveDot), findsNothing);
    });

    testWidgets('a round to come is named in a fainter white', (tester) async {
      await pump(tester, [first, second(RoundStep.coming)]);

      Color? colorOf(String text) =>
          tester.widget<Text>(find.text(text)).style?.color;
      expect(colorOf('1er tour'), baroWhite);
      expect(colorOf('2nd tour'), isNot(baroWhite));
      expect(colorOf('2nd tour')?.a, lessThan(baroWhite.a));
    });

    testWidgets('the live round fills in red, a round over in white', (
      tester,
    ) async {
      await pump(tester, [
        const DaySegment(
          round: 1,
          opens: '08:00',
          closes: '18:00',
          step: RoundStep.done,
        ),
        second(RoundStep.live),
      ]);

      final fills = tester.widgetList<DecoratedBox>(
        find.descendant(
          of: find.byType(FractionallySizedBox),
          matching: find.byType(DecoratedBox),
        ),
      );
      expect(
        fills.map((fill) => (fill.decoration as BoxDecoration).color),
        [baroWhite, baroRed],
      );
    });

    testWidgets('the memory tracker sees the strip come and go', (
      tester,
    ) async {
      final seen = <ObjectEvent>[];
      void track(ObjectEvent event) {
        if (event.object is State<DayStrip>) seen.add(event);
      }

      FlutterMemoryAllocations.instance.addListener(track);
      addTearDown(
        () => FlutterMemoryAllocations.instance.removeListener(track),
      );

      await pump(tester, [first, second(RoundStep.coming)]);
      await tester.pumpWidget(const SizedBox.shrink());

      expect(seen.map((event) => event.runtimeType), [
        ObjectCreated,
        ObjectDisposed,
      ]);
    });

    testWidgets('the first round is wider than the second', (tester) async {
      await pump(tester, [first, second(RoundStep.coming)]);

      // A Spacer is an Expanded too, around an empty box.
      final segments = tester
          .widgetList<Expanded>(find.byType(Expanded))
          .where((expanded) => expanded.child is! SizedBox);
      expect(segments.map((segment) => segment.flex), [3, 2]);
    });

    testWidgets('a duel alone fills the strip', (tester) async {
      await pump(tester, [second(RoundStep.live)]);

      expect(find.text('1er tour'), findsNothing);
      expect(find.text('18h'), findsOneWidget);
      expect(find.text('20h'), findsOneWidget);
    });

    testWidgets('a screen reader hears where the day stands', (tester) async {
      await pump(tester, [first, second(RoundStep.coming)]);

      expect(
        find.bySemanticsLabel(
          '1er tour de 8h à 18h, en cours. 2nd tour de 18h à 20h, à venir',
        ),
        findsOneWidget,
      );

      await pump(tester, [
        const DaySegment(
          round: 1,
          opens: '08:00',
          closes: '18:00',
          step: RoundStep.done,
        ),
        second(RoundStep.live),
      ]);
      expect(
        find.bySemanticsLabel(RegExp('1er tour de 8h à 18h, terminé')),
        findsOneWidget,
      );
    });

    testWidgets('moves on its own as time goes by', (tester) async {
      var clock = now;
      await tester.pumpWidget(
        themed(
          Scaffold(
            body: DayStrip(
              segments: [first, second(RoundStep.coming)],
              deadline: DateTime(2027, 1, 12, 18),
              now: () => clock,
            ),
          ),
        ),
      );
      double fill() => tester
          .widget<FractionallySizedBox>(find.byType(FractionallySizedBox).first)
          .widthFactor!;
      expect(fill(), closeTo(.2, 1e-9));

      clock = DateTime(2027, 1, 12, 13);
      await tester.pump(const Duration(seconds: 30));

      expect(fill(), closeTo(.5, 1e-9));
    });
  });
}
