import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/round_tabs.dart';

import '../../helpers/fixtures.dart';

void main() {
  Widget tabs({int? initialRound, Widget? trailing, Widget? firstTrailing}) {
    return themed(
      Scaffold(
        body: initialRound == null
            ? RoundTabs(
                first: const Text('premier'),
                second: const Text('second'),
                trailing: trailing,
                firstTrailing: firstTrailing,
              )
            : RoundTabs(
                initialRound: initialRound,
                first: const Text('premier'),
                second: const Text('second'),
                trailing: trailing,
                firstTrailing: firstTrailing,
              ),
      ),
    );
  }

  void expectChosen(WidgetTester tester, {required int round}) {
    for (final (tab, label) in [(1, '1er tour'), (2, '2nd tour')]) {
      expect(
        tester.getSemantics(find.text(label)),
        isSemantics(label: label, isButton: true, isSelected: tab == round),
        reason: label,
      );
    }
  }

  testWidgets('opens on the first round, its tab chosen', (tester) async {
    await tester.pumpWidget(tabs());

    expect(find.text('premier'), findsOneWidget);
    expect(find.text('second'), findsNothing);
    expectChosen(tester, round: 1);
  });

  testWidgets('a tap opens the other round, and chooses its tab', (
    tester,
  ) async {
    await tester.pumpWidget(tabs());

    await tester.tap(find.text('2nd tour'));
    await tester.pump();

    expect(find.text('premier'), findsNothing);
    expect(find.text('second'), findsOneWidget);
    expectChosen(tester, round: 2);

    await tester.tap(find.text('1er tour'));
    await tester.pump();

    expect(find.text('premier'), findsOneWidget);
    expectChosen(tester, round: 1);
  });

  testWidgets('can open on the second round', (tester) async {
    await tester.pumpWidget(tabs(initialRound: 2));

    expect(find.text('second'), findsOneWidget);
    expect(find.text('premier'), findsNothing);
    expectChosen(tester, round: 2);
  });

  testWidgets('follow the round to show first when it changes', (
    tester,
  ) async {
    await tester.pumpWidget(tabs(initialRound: 1));
    await tester.pumpWidget(tabs(initialRound: 2));

    expect(find.text('second'), findsOneWidget);
    expectChosen(tester, round: 2);
  });

  testWidgets('the same round again leaves the choice of the person', (
    tester,
  ) async {
    await tester.pumpWidget(tabs(initialRound: 2));
    await tester.tap(find.text('1er tour'));
    await tester.pump();

    await tester.pumpWidget(tabs(initialRound: 2));

    expect(find.text('premier'), findsOneWidget);
    expectChosen(tester, round: 1);
  });

  testWidgets('what follows sits at the right end of the tabs', (
    tester,
  ) async {
    await tester.pumpWidget(tabs(trailing: const Text('Partager')));

    expect(find.text('Partager'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Partager')).dx,
      greaterThan(tester.getTopRight(find.text('2nd tour')).dx),
    );
  });

  testWidgets('what belongs to the first round leaves with it', (
    tester,
  ) async {
    await tester.pumpWidget(tabs(firstTrailing: const Text('Partager')));
    expect(find.text('Partager'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Partager')).dx,
      greaterThan(tester.getTopRight(find.text('2nd tour')).dx),
    );

    await tester.tap(find.text('2nd tour'));
    await tester.pump();
    expect(find.text('Partager'), findsNothing);
    expect(find.text('2nd tour'), findsOneWidget);
  });

  testWidgets('what follows sits at the right edge of the screen', (
    tester,
  ) async {
    await tester.pumpWidget(tabs(trailing: const Text('Partager')));

    expect(
      tester.getTopRight(find.text('Partager')).dx,
      tester.getTopRight(find.byType(RoundTabs)).dx,
    );
  });

  testWidgets('a line wider than the screen scrolls sideways', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(300, 600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      tabs(
        trailing: const SizedBox(width: 120, child: Text('Partager')),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(tester.getTopRight(find.text('Partager')).dx, greaterThan(300));

    await tester.drag(find.text('1er tour'), const Offset(-300, 0));
    await tester.pump();
    expect(
      tester.getTopRight(find.text('Partager')).dx,
      lessThanOrEqualTo(300),
    );
  });
}
