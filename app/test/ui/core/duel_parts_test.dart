import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/ui/core/candidate_looks.dart';
import 'package:votidien/ui/core/duel_parts.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/pills.dart';
import 'package:votidien/ui/core/portrait.dart';
import 'package:votidien/ui/core/theme.dart';

import '../../helpers/fixtures.dart';

/// A plain look and a striped one, from the published order.
final CandidateLook plain = lookAt(0);
final CandidateLook striped = lookAt(14);

void main() {
  Future<void> show(
    WidgetTester tester, {
    CandidateLook? look,
    double won = 0,
    Candidate? person,
  }) {
    return tester.pumpWidget(
      themed(
        Scaffold(
          body: Center(
            child: Builder(
              builder: (context) => SizedBox(
                width: 200,
                height: duelBlockHeight(context),
                child: DuelBlock(
                  candidate: person ?? alix,
                  look: look ?? plain,
                  share: 600,
                  won: won,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The white labels around a text of the block.
  Finder labelsOf(String text) {
    return find.descendant(
      of: find.byType(DuelBlock),
      matching: find.ancestor(
        of: find.text(text),
        matching: find.byType(DecoratedBox),
      ),
    );
  }

  testWidgets('the finalist in their look: photo, name and share', (
    tester,
  ) async {
    await show(tester);

    expect(tester.widget<LookBar>(find.byType(LookBar)).look, plain);
    expect(tester.widget<Portrait>(find.byType(Portrait)).candidate, alix);
    expect(find.text(percentText(600)), findsOneWidget);
  });

  testWidgets('the first name over the family name, read in one piece', (
    tester,
  ) async {
    await show(tester);

    expect(
      tester.getCenter(find.text('Alix')).dy,
      lessThan(tester.getCenter(find.text('Moreau')).dy),
    );
    expect(find.bySemanticsLabel('Alix Moreau'), findsOneWidget);
    expect(find.bySemanticsLabel('Alix'), findsNothing);
  });

  testWidgets('a single name takes a single line', (tester) async {
    await show(tester, person: candidate('zoe', name: 'Zoé'));

    expect(find.text('Zoé'), findsOneWidget);
    expect(find.bySemanticsLabel('Zoé'), findsOneWidget);
  });

  testWidgets('a name never breaks: it shrinks instead', (tester) async {
    await show(tester);

    for (final part in ['Alix', 'Moreau']) {
      expect(tester.widget<Text>(find.text(part)).softWrap, isFalse);
    }
  });

  testWidgets('on a plain look, the texts take the colour that reads best', (
    tester,
  ) async {
    await show(tester);

    expect(labelsOf('Moreau'), findsNothing);
    expect(labelsOf(percentText(600)), findsNothing);
    expect(tester.widget<Text>(find.text('Moreau')).style?.color, plain.ink);
    expect(
      tester.widget<Text>(find.text(percentText(600))).style?.color,
      plain.ink,
    );
  });

  testWidgets('on stripes, the name and the share sit on white, in blue', (
    tester,
  ) async {
    await show(tester, look: striped);

    for (final text in ['Moreau', percentText(600)]) {
      final label = tester.widget<DecoratedBox>(labelsOf(text));
      expect((label.decoration as BoxDecoration).color, baroWhite);
      expect(tester.widget<Text>(find.text(text)).style?.color, baroBlue);
    }
  });

  testWidgets('no badge before the duel is won', (tester) async {
    await show(tester);

    expect(find.byType(TitlePill), findsNothing);
  });

  testWidgets('the badge of the winner fades in as the duel ends', (
    tester,
  ) async {
    await show(tester, won: 0.5);

    final badge = tester.widget<Opacity>(
      find.ancestor(of: find.byType(TitlePill), matching: find.byType(Opacity)),
    );
    expect(badge.opacity, 0.5);
  });

  testWidgets('the winner wears « Élu » or « Élue »', (tester) async {
    await show(tester, won: 1);
    expect(find.text('Élu'), findsOneWidget);

    await show(tester, won: 1, person: camille);
    expect(find.text('Élue'), findsOneWidget);
  });

  group('with a large text', () {
    double heightOf(WidgetTester tester) {
      return duelBlockHeight(tester.element(find.byType(DuelBlock)));
    }

    /// How much of the photo the badge hides, from 0 to 1.
    double hidden(WidgetTester tester) {
      final photo = tester.getRect(find.byType(Portrait));
      final badge = tester.getRect(find.byType(TitlePill));
      return (photo.bottom - badge.top) / photo.height;
    }

    testWidgets('the rectangle keeps its height at the usual size', (
      tester,
    ) async {
      await show(tester, won: 1);

      expect(heightOf(tester), 204);
    });

    testWidgets('the rectangle grows, and the share stays inside', (
      tester,
    ) async {
      await show(tester, won: 1);
      final usual = hidden(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(const SizedBox());
      await show(tester, won: 1);

      expect(tester.takeException(), isNull);
      expect(heightOf(tester), greaterThan(204));
      expect(
        tester.getRect(find.text(percentText(600))).bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(DuelBlock)).bottom),
      );
      expect(tester.getSize(find.byType(Portrait)).width, 2 * 72 - 6);
      expect(hidden(tester), lessThanOrEqualTo(usual));
    });

    testWidgets('a narrow rectangle shrinks the photo with its badge', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        themed(
          Scaffold(
            body: Center(
              child: Builder(
                builder: (context) => SizedBox(
                  width: 100,
                  height: duelBlockHeight(context),
                  child: DuelBlock(
                    candidate: alix,
                    look: plain,
                    share: 600,
                    won: 1,
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      expect(
        tester.getRect(find.byType(Portrait)).width,
        lessThanOrEqualTo(100 - 2 * 12),
      );
      expect(hidden(tester), lessThan(0.25));
    });
  });
}
