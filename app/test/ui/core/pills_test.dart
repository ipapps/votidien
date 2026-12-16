import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/pills.dart';
import 'package:votidien/ui/core/theme.dart';

import '../../helpers/fixtures.dart';

/// A screen with or without the less motion a phone can ask for, which
/// `themed` always asks.
Widget motion(Widget child, {required bool reduced}) {
  return MaterialApp(
    theme: buildTheme(),
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduced),
      child: Scaffold(body: child),
    ),
  );
}

double dotOpacity(WidgetTester tester) {
  final fade = tester.widget<FadeTransition>(
    find.descendant(
      of: find.byType(LiveDot),
      matching: find.byType(FadeTransition),
    ),
  );
  return fade.opacity.value;
}

void main() {
  Widget screen(Widget child) => themed(Scaffold(body: child));

  group('StatusPill', () {
    testWidgets('a live round has the red dot', (tester) async {
      await tester.pumpWidget(
        screen(const StatusPill(label: 'En cours', live: true)),
      );

      expect(find.text('En cours'), findsOneWidget);
      expect(find.byType(LiveDot), findsOneWidget);
    });

    testWidgets('a closed vote has none', (tester) async {
      await tester.pumpWidget(screen(const StatusPill(label: 'Fermé')));

      expect(find.text('Fermé'), findsOneWidget);
      expect(find.byType(LiveDot), findsNothing);
    });
  });

  testWidgets('the title pill says its title', (tester) async {
    await tester.pumpWidget(
      screen(const TitlePill(label: 'Présidente du jour')),
    );

    expect(find.text('Présidente du jour'), findsOneWidget);
  });

  group('LiveDot', () {
    testWidgets('breathes', (tester) async {
      await tester.pumpWidget(motion(const LiveDot(), reduced: false));
      final start = dotOpacity(tester);

      await tester.pump(const Duration(milliseconds: 700));

      expect(dotOpacity(tester), lessThan(start));
    });

    testWidgets('comes back slowly, never with a blink', (tester) async {
      await tester.pumpWidget(motion(const LiveDot(), reduced: false));
      final seen = [dotOpacity(tester)];

      for (var step = 0; step < 60; step++) {
        await tester.pump(const Duration(milliseconds: 50));
        seen.add(dotOpacity(tester));
      }

      for (final (index, opacity) in seen.skip(1).indexed) {
        expect(
          (opacity - seen[index]).abs(),
          lessThan(0.2),
          reason: 'step $index',
        );
      }
      final dimmest = seen.reduce(min);
      expect(dimmest, lessThan(0.5));
      expect(seen.last, greaterThan(dimmest));
    });

    testWidgets('stays still when less motion is asked', (tester) async {
      await tester.pumpWidget(screen(const LiveDot()));

      await tester.pump(const Duration(milliseconds: 700));

      expect(dotOpacity(tester), 1);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('stops when less motion is asked on the way', (tester) async {
      await tester.pumpWidget(motion(const LiveDot(), reduced: false));
      await tester.pump(const Duration(milliseconds: 700));
      expect(dotOpacity(tester), lessThan(1));

      await tester.pumpWidget(motion(const LiveDot(), reduced: true));
      await tester.pump(const Duration(milliseconds: 300));

      expect(dotOpacity(tester), 1);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('stops breathing with the screen', (tester) async {
      await tester.pumpWidget(motion(const LiveDot(), reduced: false));
      await tester.pump(const Duration(milliseconds: 300));

      await tester.pumpWidget(motion(const SizedBox(), reduced: false));

      expect(tester.takeException(), isNull);
      expect(find.byType(LiveDot), findsNothing);
    });
  });
}
