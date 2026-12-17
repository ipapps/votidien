import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/shifts.dart';
import 'package:votidien/domain/models/trends.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/portrait.dart';
import 'package:votidien/ui/features/trends/views/record_section.dart';

import '../../../../helpers/fixtures.dart';

const noShifts = Shifts(day: null, daily: [], transfers: [], loyalty: []);

final Candidate dora = candidate('dora', name: 'Dora Lemoine', sex: Sex.female);

final Map<String, Candidate> everyone = {...candidatesById, dora.id: dora};

Trends trendsWith({
  int evenings = 10,
  List<Tally> wins = const [],
  Streak? currentStreak,
  Streak? recordStreak,
  List<Tally> duels = const [],
}) {
  return Trends(
    days: 12,
    evenings: evenings,
    wins: wins,
    currentStreak: currentStreak,
    recordStreak: recordStreak,
    duels: duels,
    week: null,
    turnout: null,
    turnover: null,
    gainer: null,
    loser: null,
    shifts: noShifts,
  );
}

void main() {
  Future<void> pump(WidgetTester tester, Widget child) {
    return tester.pumpWidget(
      themed(Scaffold(body: SingleChildScrollView(child: child))),
    );
  }

  Future<void> pumpLeaders(WidgetTester tester, List<Tally> wins) {
    return pump(
      tester,
      LeaderPanel(
        trends: trendsWith(evenings: 2, wins: wins),
        candidates: everyone,
      ),
    );
  }

  Future<void> pumpRecord(
    WidgetTester tester,
    Trends trends, {
    Map<String, Candidate>? candidates,
  }) {
    return pump(
      tester,
      RecordSection(trends: trends, candidates: candidates ?? everyone),
    );
  }

  group('LeaderPanel', () {
    testWidgets('before any closed evening, it waits', (tester) async {
      await pumpLeaders(tester, const []);

      expect(find.text('Le plus élu'), findsOneWidget);
      expect(find.text('Pas encore de soirée close.'), findsOneWidget);
      expect(find.byType(Portrait), findsNothing);
    });

    testWidgets('one man leads as « le plus élu », untied', (tester) async {
      await pumpLeaders(tester, const [
        Tally(candidateId: 'alix', count: 1),
        Tally(candidateId: 'basile', count: 0),
      ]);

      expect(find.text('Le plus élu'), findsOneWidget);
      expect(find.byType(Portrait), findsOneWidget);
      expect(find.text('Alix Moreau'), findsOneWidget);
      expect(
        find.text('${countText(1, 'soirée gagnée', '')} sur 2'),
        findsOneWidget,
      );
      expect(find.text('Pas encore de soirée close.'), findsNothing);
    });

    testWidgets('one woman leads as « la plus élue »', (tester) async {
      await pumpLeaders(tester, const [
        Tally(candidateId: 'camille', count: 2),
      ]);

      expect(find.text('La plus élue'), findsOneWidget);
      expect(
        find.text('${countText(2, '', 'soirées gagnées')} sur 2'),
        findsOneWidget,
      );
    });

    testWidgets('tied men are all named, « les plus élus »', (tester) async {
      await pumpLeaders(tester, const [
        Tally(candidateId: 'alix', count: 1),
        Tally(candidateId: 'basile', count: 1),
      ]);

      expect(find.text('Les plus élus'), findsOneWidget);
      expect(find.byType(Portrait), findsNWidgets(2));
      expect(find.text('Alix Moreau et Basile Renard'), findsOneWidget);
      expect(
        find.text('${countText(1, 'soirée gagnée', '')} sur 2, à égalité'),
        findsOneWidget,
      );
    });

    testWidgets('a woman tied with a man leaves « les plus élus »', (
      tester,
    ) async {
      await pumpLeaders(tester, const [
        Tally(candidateId: 'camille', count: 1),
        Tally(candidateId: 'alix', count: 1),
      ]);

      expect(find.text('Les plus élus'), findsOneWidget);
    });

    group('with a large text', () {
      Future<void> pumpAt(WidgetTester tester, List<Tally> wins) {
        tester.view
          ..physicalSize = const Size(375, 2000)
          ..devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        return pumpLeaders(tester, wins);
      }

      List<double> sizes(WidgetTester tester) => [
        for (final portrait in tester.widgetList<Portrait>(
          find.byType(Portrait),
        ))
          portrait.size,
      ];

      testWidgets('the portrait grows as much as the text', (tester) async {
        await pumpAt(tester, const [Tally(candidateId: 'alix', count: 2)]);

        expect(sizes(tester), [128]);
      });

      testWidgets('three tied portraits share one line', (tester) async {
        await pumpAt(tester, const [
          Tally(candidateId: 'alix', count: 1),
          Tally(candidateId: 'basile', count: 1),
          Tally(candidateId: 'camille', count: 1),
        ]);

        expect(tester.takeException(), isNull);
        // 375 shared by three, each with its gap of 8.
        expect(sizes(tester), everyElement(375 / 3 - 8));
      });
    });

    testWidgets('tied women lead as « les plus élues »', (tester) async {
      await pumpLeaders(tester, const [
        Tally(candidateId: 'camille', count: 1),
        Tally(candidateId: 'dora', count: 1),
      ]);

      expect(find.text('Les plus élues'), findsOneWidget);
    });
  });

  group('RecordSection', () {
    testWidgets('the evenings won count one or many', (tester) async {
      await pumpRecord(
        tester,
        trendsWith(
          wins: const [
            Tally(candidateId: 'alix', count: 7),
            Tally(candidateId: 'basile', count: 1),
          ],
        ),
      );

      expect(find.text('Palmarès'), findsOneWidget);
      expect(find.text('Soirées gagnées'), findsOneWidget);
      expect(find.text('soirées gagnées sur 10'), findsOneWidget);
      expect(find.text('soirée gagnée sur 10'), findsOneWidget);
      expect(find.text('7'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      expect(find.text('Pas encore de vainqueur.'), findsNothing);
    });

    testWidgets('the duels count one or many', (tester) async {
      await pumpRecord(
        tester,
        trendsWith(
          duels: const [
            Tally(candidateId: 'alix', count: 10),
            Tally(candidateId: 'basile', count: 1),
          ],
        ),
      );

      expect(find.text('Duels disputés'), findsOneWidget);
      expect(find.text('duels disputés sur 10 soirées'), findsOneWidget);
      expect(find.text('duel disputé sur 10 soirées'), findsOneWidget);
      expect(find.text('Pas encore de duel.'), findsNothing);
    });

    testWidgets('a first evening is said in the singular', (tester) async {
      await pumpRecord(
        tester,
        trendsWith(
          evenings: 1,
          duels: const [Tally(candidateId: 'alix', count: 1)],
        ),
      );

      expect(find.text('duel disputé sur 1 soirée'), findsOneWidget);
    });

    testWidgets('a running series and an older record are both said', (
      tester,
    ) async {
      await pumpRecord(
        tester,
        trendsWith(
          currentStreak: const Streak(
            candidateId: 'basile',
            evenings: 1,
            lastDay: '2027-01-12',
          ),
          recordStreak: const Streak(
            candidateId: 'alix',
            evenings: 5,
            lastDay: '2027-01-08',
          ),
        ),
      );

      expect(find.text("Séries d'affilée"), findsOneWidget);
      expect(find.text('soirée, série en cours'), findsOneWidget);
      expect(find.text("soirées, record jusqu'au 8 janvier"), findsOneWidget);
      expect(find.text('Basile Renard'), findsOneWidget);
      expect(find.text('Alix Moreau'), findsOneWidget);
      expect(find.textContaining('record en cours'), findsNothing);
      expect(find.text('Pas encore de série.'), findsNothing);
    });

    testWidgets('a record still running is said once', (tester) async {
      const run = Streak(
        candidateId: 'alix',
        evenings: 2,
        lastDay: '2027-01-12',
      );

      await pumpRecord(
        tester,
        trendsWith(currentStreak: run, recordStreak: run),
      );

      expect(find.text('soirées, record en cours'), findsOneWidget);
      expect(find.text('Alix Moreau'), findsOneWidget);
      expect(find.textContaining("jusqu'au"), findsNothing);
      expect(find.textContaining('série en cours'), findsNothing);
    });

    testWidgets('an older record of one evening is said in the singular', (
      tester,
    ) async {
      await pumpRecord(
        tester,
        trendsWith(
          recordStreak: const Streak(
            candidateId: 'alix',
            evenings: 1,
            lastDay: '2027-01-01',
          ),
        ),
      );

      expect(find.text("soirée, record jusqu'au 1er janvier"), findsOneWidget);
    });

    testWidgets('every empty indicator says what it waits for', (
      tester,
    ) async {
      await pumpRecord(tester, trendsWith());

      expect(find.text('Pas encore de vainqueur.'), findsOneWidget);
      expect(find.text('Pas encore de série.'), findsOneWidget);
      expect(find.text('Pas encore de duel.'), findsOneWidget);
      expect(find.byType(Portrait), findsNothing);
    });

    testWidgets('a candidate missing from the list is skipped', (
      tester,
    ) async {
      await pumpRecord(
        tester,
        trendsWith(
          wins: const [Tally(candidateId: 'zoe', count: 1)],
          currentStreak: const Streak(
            candidateId: 'zoe',
            evenings: 1,
            lastDay: '2027-01-12',
          ),
          recordStreak: const Streak(
            candidateId: 'yann',
            evenings: 3,
            lastDay: '2027-01-08',
          ),
          duels: const [Tally(candidateId: 'zoe', count: 1)],
        ),
      );

      expect(find.text('Pas encore de vainqueur.'), findsOneWidget);
      expect(find.text('Pas encore de série.'), findsOneWidget);
      expect(find.text('Pas encore de duel.'), findsOneWidget);
    });
  });
}
