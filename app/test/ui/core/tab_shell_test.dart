import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:votidien/ui/core/tab_shell.dart';
import 'package:votidien/ui/core/theme.dart';

import '../../helpers/fonts.dart';
import '../../helpers/still_animations.dart';

const _labels = ['Direct', 'Candidats', 'Tendances', 'À propos'];

/// Four branches in the order of the tabs, each one showing its address and
/// a link to a sheet inside it.
Widget _shell() {
  StatefulShellBranch branch(String path) {
    return StatefulShellBranch(
      routes: [
        GoRoute(
          path: path,
          builder: (context, state) => Column(
            children: [
              Text('page $path'),
              TextButton(
                onPressed: () => context.go('${path == '/' ? '' : path}/fiche'),
                child: Text('ouvrir $path'),
              ),
            ],
          ),
          routes: [
            GoRoute(
              path: 'fiche',
              builder: (context, state) => Text('fiche $path'),
            ),
          ],
        ),
      ],
    );
  }

  return MaterialApp.router(
    theme: buildTheme(),
    builder: stillAnimations,
    routerConfig: GoRouter(
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) => TabShell(shell: shell),
          branches: [
            branch('/'),
            branch('/candidats'),
            branch('/tendance'),
            branch('/a-propos'),
          ],
        ),
      ],
    ),
  );
}

void main() {
  TextStyle? styleOf(WidgetTester tester, String label) {
    return tester.widget<Text>(find.text(label)).style;
  }

  Color markOf(WidgetTester tester, String label) {
    final tab = find.ancestor(
      of: find.text(label),
      matching: find.byType(Column),
    );
    return tester
        .widget<ColoredBox>(
          find.descendant(of: tab.first, matching: find.byType(ColoredBox)),
        )
        .color;
  }

  void expectChosen(WidgetTester tester, String chosen) {
    for (final label in _labels) {
      final isChosen = label == chosen;
      expect(
        tester.getSemantics(find.text(label)),
        isSemantics(label: label, isButton: true, isSelected: isChosen),
        reason: label,
      );
      final style = styleOf(tester, label);
      expect(style?.color, isChosen ? baroBlue : baroMuted, reason: label);
      expect(
        style?.fontWeight,
        isChosen ? FontWeight.w700 : FontWeight.w500,
        reason: label,
      );
      expect(
        markOf(tester, label),
        isChosen ? baroRed : Colors.transparent,
        reason: label,
      );
    }
  }

  testWidgets('shows the four tabs in order, under the screen', (
    tester,
  ) async {
    await tester.pumpWidget(_shell());

    expect(find.text('page /'), findsOneWidget);
    final lefts = [
      for (final label in _labels) tester.getCenter(find.text(label)).dx,
    ];
    expect(lefts, orderedEquals([...lefts]..sort()));
    for (final label in _labels) {
      expect(
        tester.getTopLeft(find.text(label)).dy,
        greaterThan(tester.getBottomLeft(find.text('page /')).dy),
      );
    }
  });

  testWidgets('on a tablet, the tabs stay under the column of the page', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1032, 1376)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_shell());

    final first = tester.getCenter(find.text(_labels.first)).dx;
    final last = tester.getCenter(find.text(_labels.last)).dx;
    expect(first, greaterThan((1032 - pageMaxWidth) / 2));
    expect(last, lessThan((1032 + pageMaxWidth) / 2));
    expect((first + last) / 2, closeTo(1032 / 2, 0.5));
  });

  testWidgets('the first tab is chosen at the start', (tester) async {
    await tester.pumpWidget(_shell());

    expectChosen(tester, 'Direct');
  });

  testWidgets('a tap on a tab shows its branch and marks it', (tester) async {
    await tester.pumpWidget(_shell());

    await tester.tap(find.text('Tendances'));
    await tester.pumpAndSettle();

    expect(find.text('page /tendance'), findsOneWidget);
    expectChosen(tester, 'Tendances');

    await tester.tap(find.text('À propos'));
    await tester.pumpAndSettle();

    expect(find.text('page /a-propos'), findsOneWidget);
    expectChosen(tester, 'À propos');

    await tester.tap(find.text('Candidats'));
    await tester.pumpAndSettle();

    expect(find.text('page /candidats'), findsOneWidget);
    expectChosen(tester, 'Candidats');

    await tester.tap(find.text('Direct'));
    await tester.pumpAndSettle();

    expect(find.text('page /'), findsOneWidget);
    expectChosen(tester, 'Direct');
  });

  testWidgets('a tap on the chosen tab brings it back to its start', (
    tester,
  ) async {
    await tester.pumpWidget(_shell());
    await tester.tap(find.text('Candidats'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ouvrir /candidats'));
    await tester.pumpAndSettle();
    expect(find.text('fiche /candidats'), findsOneWidget);

    await tester.tap(find.text('Candidats'));
    await tester.pumpAndSettle();

    expect(find.text('page /candidats'), findsOneWidget);
    expect(find.text('fiche /candidats'), findsNothing);
    expectChosen(tester, 'Candidats');
  });

  testWidgets('another tab keeps where it was left', (tester) async {
    await tester.pumpWidget(_shell());
    await tester.tap(find.text('Candidats'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ouvrir /candidats'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tendances'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Candidats'));
    await tester.pumpAndSettle();

    expect(find.text('fiche /candidats'), findsOneWidget);
  });

  group('the size of the labels', () {
    setUpAll(loadRealFonts);

    List<TextScaler?> scalers(WidgetTester tester) {
      return [
        for (final label in _labels)
          tester.widget<Text>(find.text(label)).textScaler,
      ];
    }

    testWidgets('is the usual one at the usual text size', (tester) async {
      tester.view
        ..physicalSize = const Size(1000, 800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_shell());
      await tester.pumpAndSettle();

      expect(scalers(tester), everyElement(TextScaler.noScaling));
    });

    testWidgets('grows as far as the room allows, one for all four', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(400, 800)
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(_shell());
      await tester.pumpAndSettle();

      final all = scalers(tester);
      expect(all.toSet(), hasLength(1));
      expect(all.first!.scale(15), lessThan(2 * 15));
      // The widest takes its tab of 100, less 6 on each side.
      final widest = [
        for (final label in _labels) tester.getSize(find.text(label)).width,
      ].reduce((a, b) => a > b ? a : b);
      expect(widest, lessThanOrEqualTo(88.5));
      final boxes = [
        for (final label in _labels) tester.getRect(find.text(label)),
      ];
      for (final (left, right) in [
        (boxes[0], boxes[1]),
        (boxes[1], boxes[2]),
        (boxes[2], boxes[3]),
      ]) {
        expect(right.left - left.right, greaterThanOrEqualTo(12));
      }
    });

    testWidgets('leaves its margins to the widest label, in bold', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(400, 800)
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(_shell());
      await tester.pumpAndSettle();

      // A label in bold is the widest it gets: chosen, each still takes its
      // tab of 100, less 6 on each side.
      for (final label in _labels) {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(tester.getSize(find.text(label)).width, lessThanOrEqualTo(88.5));
      }
    });

    testWidgets('follows the text the phone asks when it fits', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(2000, 800)
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(_shell());
      await tester.pumpAndSettle();

      expect(scalers(tester), everyElement(const TextScaler.linear(1.2)));
    });
  });
}
