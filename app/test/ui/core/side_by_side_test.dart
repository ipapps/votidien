import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/side_by_side.dart';

import '../../helpers/fixtures.dart';

void main() {
  const panel = Key('panel');
  const results = Key('results');

  Future<void> pump(
    WidgetTester tester, {
    bool withResults = true,
    double width = 1376,
  }) async {
    tester.view
      ..physicalSize = Size(width, 1032)
      ..devicePixelRatio = 1
      ..padding = const FakeViewPadding(top: 24);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      themed(
        Scaffold(
          body: SideBySide(
            panel: const SizedBox(key: panel, height: 300),
            results: withResults
                ? const SizedBox(key: results, height: 600)
                : null,
          ),
        ),
      ),
    );
  }

  testWidgets('the panel goes on the left, the results on the right', (
    tester,
  ) async {
    await pump(tester);

    final left = tester.getRect(find.byKey(panel));
    final right = tester.getRect(find.byKey(results));
    expect(left.width, 400);
    expect(right.left, left.right + 48);
    expect(right.width, 560);
  });

  testWidgets('the two stay in the middle of the screen', (tester) async {
    await pump(tester);

    final left = tester.getRect(find.byKey(panel)).left;
    final right = tester.getRect(find.byKey(results)).right;
    expect(left, closeTo(1376 - right, 0.01));
  });

  testWidgets('the panel keeps clear of the status bar', (tester) async {
    await pump(tester);

    expect(tester.getRect(find.byKey(panel)).top, 24 + 32);
  });

  testWidgets('the panel is rounded on every side', (tester) async {
    await pump(tester);

    final clip = tester.widget<ClipRRect>(
      find.ancestor(of: find.byKey(panel), matching: find.byType(ClipRRect)),
    );
    expect(clip.borderRadius, BorderRadius.circular(32));
  });

  testWidgets('without results, the panel stays on its own', (tester) async {
    await pump(tester, withResults: false);

    expect(find.byKey(panel), findsOneWidget);
    expect(find.byKey(results), findsNothing);
  });

  testWidgets('a long page scrolls as one', (tester) async {
    await pump(tester, width: 1032);

    expect(
      find.ancestor(
        of: find.byKey(results),
        matching: find.byType(SingleChildScrollView),
      ),
      findsOneWidget,
    );
  });
}
