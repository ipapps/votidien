import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/candidate_looks.dart';
import 'package:votidien/ui/core/duel_parts.dart';
import 'package:votidien/ui/core/duel_race.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/portrait.dart';
import 'package:votidien/ui/core/race_timeline.dart';
import 'package:votidien/ui/core/theme.dart';

import '../../helpers/fixtures.dart';

/// Without the still animations of `themed`, as on a phone that allows motion.
Widget moving(Widget child) {
  return MaterialApp(
    theme: buildTheme(),
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );
}

const evening = DuelFrame(
  day: '2027-01-11',
  places: [('alix', 600), ('basile', 400)],
  voters: 1504,
);

Finder blockOf(String id) {
  return find.byWidgetPredicate(
    (widget) => widget is DuelBlock && widget.candidate.id == id,
  );
}

double opacityOf(WidgetTester tester, String id) {
  return tester
      .widget<Opacity>(
        find.ancestor(of: blockOf(id), matching: find.byType(Opacity)).first,
      )
      .opacity;
}

void main() {
  testWidgets('two rectangles as wide as the shares, the winner on the left', (
    tester,
  ) async {
    await tester.pumpWidget(
      moving(DuelRace(frames: const [evening], candidates: candidatesById)),
    );

    final winner = tester.getRect(blockOf('alix'));
    final other = tester.getRect(blockOf('basile'));
    expect(winner.left, lessThan(other.left));
    expect(winner.width / other.width, closeTo(600 / 400, 0.02));
    expect(find.text(percentText(600)), findsOneWidget);
    expect(find.text(percentText(400)), findsOneWidget);
  });

  testWidgets('each finalist sits inside their rectangle', (tester) async {
    await tester.pumpWidget(
      moving(DuelRace(frames: const [evening], candidates: candidatesById)),
    );

    for (final (id, family) in [('alix', 'Moreau'), ('basile', 'Renard')]) {
      expect(
        find.descendant(of: blockOf(id), matching: find.byType(Portrait)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: blockOf(id), matching: find.text(family)),
        findsOneWidget,
      );
    }
    expect(
      tester.getRect(find.text('Alix')).top,
      lessThan(tester.getRect(find.text('Moreau')).top),
    );
  });

  testWidgets('the photo sits in the middle of its rectangle', (tester) async {
    await tester.pumpWidget(
      moving(DuelRace(frames: const [evening], candidates: candidatesById)),
    );

    for (final id in ['alix', 'basile']) {
      final block = tester.getRect(blockOf(id));
      final photo = tester.getRect(
        find.descendant(of: blockOf(id), matching: find.byType(Portrait)),
      );
      expect(photo.center.dx, closeTo(block.center.dx, 1));
      expect(photo.width, greaterThan(60));
    }
  });

  testWidgets('only the winner wears the badge', (tester) async {
    await tester.pumpWidget(
      moving(DuelRace(frames: const [evening], candidates: candidatesById)),
    );

    expect(
      find.descendant(of: blockOf('alix'), matching: find.text(alix.elected)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: blockOf('basile'), matching: find.text('Élu')),
      findsNothing,
    );
  });

  testWidgets('each rectangle wears the look of its candidate', (tester) async {
    await tester.pumpWidget(
      moving(DuelRace(frames: const [evening], candidates: candidatesById)),
    );

    expect(tester.widget<DuelBlock>(blockOf('alix')).look.hue, lookAt(0).hue);
    expect(
      tester.widget<DuelBlock>(blockOf('basile')).look.hue,
      lookAt(1).hue,
    );
  });

  testWidgets('on stripes, the name and the share sit on white', (
    tester,
  ) async {
    Future<void> showBlock(int place) => tester.pumpWidget(
      moving(
        SizedBox(
          width: 200,
          height: 300,
          child: DuelBlock(
            candidate: alix,
            look: lookAt(place),
            share: 600,
            won: 0,
          ),
        ),
      ),
    );
    Finder labelsOf(String text) => find.descendant(
      of: find.byType(DuelBlock),
      matching: find.ancestor(
        of: find.text(text),
        matching: find.byType(DecoratedBox),
      ),
    );

    await showBlock(14);
    for (final text in ['Moreau', percentText(600)]) {
      final label = tester.widget<DecoratedBox>(labelsOf(text));
      expect((label.decoration as BoxDecoration).color, baroWhite);
    }

    await showBlock(0);
    expect(labelsOf('Moreau'), findsNothing);
    expect(labelsOf(percentText(600)), findsNothing);
  });

  testWidgets('the two rectangles run edge to edge, apart in the middle', (
    tester,
  ) async {
    await tester.pumpWidget(
      moving(DuelRace(frames: const [evening], candidates: candidatesById)),
    );

    final bar = tester.getRect(
      find.ancestor(of: blockOf('alix'), matching: find.byType(Stack)).first,
    );
    final winner = tester.getRect(blockOf('alix'));
    final other = tester.getRect(blockOf('basile'));
    expect(winner.left, closeTo(bar.left, 0.01));
    expect(other.right, closeTo(bar.right, 0.01));
    expect(winner.right, lessThan(other.left));
  });

  testWidgets('blank votes are counted under the evening', (tester) async {
    await tester.pumpWidget(
      moving(
        DuelRace(
          frames: const [
            DuelFrame(
              day: '2027-01-11',
              places: [('alix', 600), ('basile', 400)],
              voters: 1000,
              blankVotes: 50,
            ),
          ],
          candidates: candidatesById,
        ),
      ),
    );

    expect(find.text(blankText(50, 1000)), findsOneWidget);
  });

  testWidgets('an evening without a blank vote says nothing of them', (
    tester,
  ) async {
    await tester.pumpWidget(
      moving(DuelRace(frames: const [evening], candidates: candidatesById)),
    );

    expect(find.textContaining('Votes blancs'), findsNothing);
  });

  testWidgets('the date line counts the voters', (tester) async {
    await tester.pumpWidget(
      moving(DuelRace(frames: const [evening], candidates: candidatesById)),
    );

    expect(find.text('lundi 11 janvier'), findsOneWidget);
    expect(find.byIcon(Icons.person), findsOneWidget);
    expect(find.text(thousandsText(1504)), findsOneWidget);
  });

  testWidgets('new finalists take the place of the old ones in a fade', (
    tester,
  ) async {
    await tester.pumpWidget(
      moving(
        DuelRace(
          frames: const [
            DuelFrame(
              day: '2027-01-10',
              places: [('camille', 550), ('basile', 450)],
            ),
            evening,
          ],
          candidates: candidatesById,
        ),
      ),
    );
    await tester.tap(find.byTooltip('Relancer'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));

    expect(opacityOf(tester, 'camille'), closeTo(0.5, 0.05));
    expect(opacityOf(tester, 'alix'), closeTo(0.5, 0.05));
    expect(opacityOf(tester, 'basile'), 1);
    await tester.pumpAndSettle();
    expect(blockOf('camille'), findsNothing);
  });

  testWidgets('a new winner slides to the left', (tester) async {
    await tester.pumpWidget(
      moving(
        DuelRace(
          frames: const [
            DuelFrame(
              day: '2027-01-10',
              places: [('basile', 550), ('alix', 450)],
            ),
            evening,
          ],
          candidates: candidatesById,
        ),
      ),
    );
    await tester.tap(find.byTooltip('Relancer'));
    await tester.pump();
    final before = tester.getRect(blockOf('alix')).left;
    await tester.pump(const Duration(milliseconds: 450));
    final midway = tester.getRect(blockOf('alix')).left;
    await tester.pumpAndSettle();
    final after = tester.getRect(blockOf('alix')).left;

    expect(before, greaterThan(midway));
    expect(midway, greaterThan(after));
    expect(find.byType(RaceTimeline), findsOneWidget);
  });

  testWidgets('reads the evening to a screen reader', (tester) async {
    await tester.pumpWidget(
      themed(
        Scaffold(
          body: DuelRace(frames: const [evening], candidates: candidatesById),
        ),
      ),
    );

    expect(
      find.bySemanticsLabel(
        '2nd tour du lundi 11 janvier : '
        'Alix Moreau, ${alix.elected.toLowerCase()}, ${percentText(600)} ; '
        'Basile Renard, ${percentText(400)}',
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('${thousandsText(1504)} votants'),
      findsOneWidget,
    );
  });

  testWidgets('without any evening, it shows nothing', (tester) async {
    await tester.pumpWidget(
      moving(const DuelRace(frames: [], candidates: {})),
    );

    expect(find.byType(DuelBlock), findsNothing);
  });
}
