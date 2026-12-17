import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/countdown.dart';

import '../../helpers/fixtures.dart';

void main() {
  Widget screen(Widget child) => themed(Scaffold(body: Center(child: child)));

  /// One minute before the deadline, on a clock that the test moves.
  Widget minuteLeft(DateTime Function() now) {
    return screen(
      Countdown(
        deadline: DateTime(2027, 1, 1, 0, 1),
        style: const TextStyle(fontSize: 20),
        now: now,
      ),
    );
  }

  group('Countdown', () {
    testWidgets('shows the hours, the minutes and the seconds left', (
      tester,
    ) async {
      await tester.pumpWidget(minuteLeft(() => DateTime(2027)));

      expect(find.text('0'), findsNWidgets(5));
      expect(find.text('1'), findsOneWidget);
      expect(find.text(':'), findsNWidgets(2));
    });

    testWidgets('a screen reader hears it in one piece', (tester) async {
      await tester.pumpWidget(minuteLeft(() => DateTime(2027)));

      expect(find.bySemanticsLabel('00:01:00'), findsOneWidget);
    });

    testWidgets('each figure keeps its own box, the colons do not', (
      tester,
    ) async {
      await tester.pumpWidget(minuteLeft(() => DateTime(2027)));

      final row = tester.widget<Row>(
        find.descendant(of: find.byType(Countdown), matching: find.byType(Row)),
      );
      expect(row.children.map((child) => child.runtimeType), [
        SizedBox,
        SizedBox,
        Text,
        SizedBox,
        SizedBox,
        Text,
        SizedBox,
        SizedBox,
      ]);
    });

    testWidgets('the box of a figure grows with the text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(minuteLeft(() => DateTime(2027)));

      final box = tester.widget<SizedBox>(
        find
            .descendant(
              of: find.byType(Countdown),
              matching: find.byType(SizedBox),
            )
            .first,
      );
      expect(box.width, closeTo(40 * 1012 / 2048, 1e-9));
    });

    testWidgets('counts down every second', (tester) async {
      var now = DateTime(2027);
      await tester.pumpWidget(minuteLeft(() => now));

      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));

      expect(find.bySemanticsLabel('00:00:59'), findsOneWidget);
    });

    testWidgets('a style without a size still counts', (tester) async {
      await tester.pumpWidget(
        screen(
          Countdown(
            deadline: DateTime(2027, 1, 1, 2),
            style: const TextStyle(),
            now: () => DateTime(2027),
          ),
        ),
      );

      expect(find.bySemanticsLabel('02:00:00'), findsOneWidget);
    });

    testWidgets('stops its timer with the screen', (tester) async {
      await tester.pumpWidget(minuteLeft(() => DateTime(2027)));

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));

      expect(tester.takeException(), isNull);
    });

    testWidgets('starts and ends its life with the framework', (tester) async {
      final seen = <ObjectEvent>[];
      void track(ObjectEvent event) {
        if (event.object is State<Countdown>) seen.add(event);
      }

      FlutterMemoryAllocations.instance.addListener(track);
      addTearDown(
        () => FlutterMemoryAllocations.instance.removeListener(track),
      );

      await tester.pumpWidget(minuteLeft(() => DateTime(2027)));
      await tester.pumpWidget(const SizedBox());

      expect(seen.map((event) => event.runtimeType), [
        ObjectCreated,
        ObjectDisposed,
      ]);
    });
  });

  group('TimeLeft', () {
    testWidgets('writes « Fin dans » over the countdown to its deadline', (
      tester,
    ) async {
      final deadline = DateTime.now().add(const Duration(hours: 3));
      await tester.pumpWidget(
        screen(
          TimeLeft(
            deadline: deadline,
            style: const TextStyle(fontSize: 20),
            captionStyle: const TextStyle(fontSize: 12),
          ),
        ),
      );

      expect(
        tester.getBottomLeft(find.text('Fin dans')).dy,
        lessThanOrEqualTo(tester.getTopLeft(find.byType(Countdown)).dy),
      );
      final countdown = tester.widget<Countdown>(find.byType(Countdown));
      expect(countdown.deadline, deadline);
      expect(countdown.style.fontSize, 20);
    });
  });
}
