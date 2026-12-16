import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/party_logo.dart';
import 'package:votidien/ui/core/portrait.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/features/results/views/winner_panel.dart';

import '../../../../helpers/fixtures.dart';

const alixWins = Place(candidateId: 'alix', votes: 6, shareTenths: 600);
const basileLoses = Place(candidateId: 'basile', votes: 4, shareTenths: 400);

void main() {
  Future<void> pumpPanel(WidgetTester tester) async {
    // A phone, tall enough for the whole panel.
    tester.view.physicalSize = const Size(1170, 4000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      themed(
        Scaffold(
          body: SingleChildScrollView(
            child: WinnerPanel(
              day: '2027-01-11',
              winner: camille,
              place: alixWins,
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('shows the evening, who wins it, and the share', (
    tester,
  ) async {
    await pumpPanel(tester);

    for (final text in [
      'lundi 11 janvier',
      'Présidente du jour',
      'Camille Aubert',
      'Parti camille',
      percentText(600),
    ]) {
      expect(find.text(text), findsOneWidget);
    }
    expect(find.byType(Portrait), findsOneWidget);
    expect(find.byType(PartyLogo), findsOneWidget);
  });

  testWidgets('leads back', (tester) async {
    await tester.pumpWidget(
      themed(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (context) => Scaffold(
                  body: SingleChildScrollView(
                    child: WinnerPanel(
                      day: '2027-01-11',
                      winner: camille,
                      place: alixWins,
                    ),
                  ),
                ),
              ),
            ),
            child: const Text('Ouvrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Ouvrir'));
    await tester.pumpAndSettle();
    expect(find.byType(WinnerPanel), findsOneWidget);

    await tester.tap(find.byTooltip('Retour'));
    await tester.pumpAndSettle();

    expect(find.byType(WinnerPanel), findsNothing);
    expect(find.text('Ouvrir'), findsOneWidget);
  });

  group('the duel bar', () {
    Future<void> pumpBar(WidgetTester tester, Place first, Place second) {
      return tester.pumpWidget(
        themed(
          Scaffold(
            body: DuelBar(first: first, second: second),
          ),
        ),
      );
    }

    List<(int, Color?)> segments(WidgetTester tester) {
      Finder inBar(Type type) {
        return find.descendant(
          of: find.byType(DuelBar),
          matching: find.byType(type),
        );
      }

      final flexes = tester.widgetList<Expanded>(inBar(Expanded));
      final boxes = tester.widgetList<DecoratedBox>(inBar(DecoratedBox));
      return [
        for (final (index, expanded) in flexes.indexed)
          (
            expanded.flex,
            (boxes.elementAt(index).decoration as BoxDecoration).color,
          ),
      ];
    }

    testWidgets('gives each side its share, in two blues', (tester) async {
      await pumpBar(tester, alixWins, basileLoses);

      expect(segments(tester), [(600, baroBlue), (400, baroBlueLight)]);
    });

    testWidgets('keeps a sliver for a side without votes', (tester) async {
      await pumpBar(
        tester,
        const Place(candidateId: 'alix', votes: 6, shareTenths: 1000),
        const Place(candidateId: 'basile', votes: 0, shareTenths: 0),
      );

      expect(segments(tester), [(1000, baroBlue), (1, baroBlueLight)]);
    });
  });
}
