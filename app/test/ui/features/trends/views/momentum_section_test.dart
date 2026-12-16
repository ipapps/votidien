import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/shifts.dart';
import 'package:votidien/domain/models/trends.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/portrait.dart';
import 'package:votidien/ui/features/trends/views/momentum_section.dart';

import '../../../../helpers/fixtures.dart';

const noShifts = Shifts(day: null, daily: [], transfers: [], loyalty: []);

const fullWeek = WeekMoves(
  fromDay: '2027-01-05',
  fromVoters: 980,
  toDay: '2027-01-12',
  toVoters: 1240,
  rise: ShareMove(candidateId: 'camille', fromTenths: 301, toTenths: 343),
  fall: ShareMove(candidateId: 'alix', fromTenths: 250, toTenths: 198),
);

const turnout = Turnout(
  latestDay: '2027-01-12',
  latestVoters: 1240,
  recordDay: '2027-01-09',
  recordVoters: 1512,
);

Trends trendsWith({WeekMoves? week, Turnout? turnout}) {
  return Trends(
    days: 12,
    evenings: 10,
    wins: const [],
    currentStreak: null,
    recordStreak: null,
    duels: const [],
    week: week,
    turnout: turnout,
    turnover: null,
    gainer: null,
    loser: null,
    shifts: noShifts,
  );
}

void main() {
  Future<void> pumpSection(
    WidgetTester tester,
    Trends trends, {
    Map<String, Candidate>? candidates,
  }) {
    return tester.pumpWidget(
      themed(
        Scaffold(
          body: SingleChildScrollView(
            child: MomentumSection(
              trends: trends,
              candidates: candidates ?? candidatesById,
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('the section names its indicators', (tester) async {
    await pumpSection(tester, trendsWith());

    expect(find.text('Dynamique'), findsOneWidget);
    expect(find.text('Hausse et baisse de la semaine'), findsOneWidget);
    expect(find.text('Participation'), findsOneWidget);
  });

  testWidgets('the week shows its two rounds, its rise and its fall', (
    tester,
  ) async {
    await pumpSection(tester, trendsWith(week: fullWeek));

    expect(
      find.text(
        'Le 1er tour du mardi 12 janvier, ${votersText(1240)}, comparé à '
        'celui du mardi 5 janvier, ${votersText(980)}.',
      ),
      findsOneWidget,
    );
    expect(find.text('Camille Aubert'), findsOneWidget);
    expect(
      find.text(
        'Plus forte hausse, de ${percentText(301)} à ${percentText(343)}',
      ),
      findsOneWidget,
    );
    expect(find.text(signedPointsText(42)), findsOneWidget);
    expect(find.text('Alix Moreau'), findsOneWidget);
    expect(
      find.text(
        'Plus forte baisse, de ${percentText(250)} à ${percentText(198)}',
      ),
      findsOneWidget,
    );
    expect(find.text(signedPointsText(-52)), findsOneWidget);
    expect(find.byType(Portrait), findsNWidgets(2));
    expect(find.text('Il faut une semaine de résultats.'), findsNothing);
    expect(find.text('Aucune hausse sur la semaine.'), findsNothing);
    expect(find.text('Aucune baisse sur la semaine.'), findsNothing);
  });

  testWidgets('without a week of results, it says what it waits for', (
    tester,
  ) async {
    await pumpSection(tester, trendsWith());

    expect(find.text('Il faut une semaine de résultats.'), findsOneWidget);
    expect(find.textContaining('Plus forte'), findsNothing);
    expect(find.textContaining('Aucune'), findsNothing);
  });

  testWidgets('a still week has neither rise nor fall', (tester) async {
    const still = WeekMoves(
      fromDay: '2027-01-05',
      fromVoters: 10,
      toDay: '2027-01-12',
      toVoters: 10,
      rise: null,
      fall: null,
    );

    await pumpSection(tester, trendsWith(week: still));

    expect(find.text('Aucune hausse sur la semaine.'), findsOneWidget);
    expect(find.text('Aucune baisse sur la semaine.'), findsOneWidget);
    expect(find.byType(Portrait), findsNothing);
  });

  testWidgets('a mover missing from the list is skipped', (tester) async {
    await pumpSection(
      tester,
      trendsWith(week: fullWeek),
      candidates: {camille.id: camille},
    );

    expect(find.text('Camille Aubert'), findsOneWidget);
    expect(find.text('Aucune hausse sur la semaine.'), findsNothing);
    expect(find.text('Aucune baisse sur la semaine.'), findsOneWidget);
  });

  testWidgets('the turnout shows the last round and the record', (
    tester,
  ) async {
    await pumpSection(tester, trendsWith(turnout: turnout));

    expect(find.text('Dernier 1er tour'), findsOneWidget);
    expect(find.text('Votants du mardi 12 janvier'), findsOneWidget);
    expect(find.text(thousandsText(1240)), findsOneWidget);
    expect(find.text('Record'), findsOneWidget);
    expect(find.text('Votants du samedi 9 janvier'), findsOneWidget);
    expect(find.text(thousandsText(1512)), findsOneWidget);
    expect(find.text('Pas encore de 1er tour.'), findsNothing);
  });

  testWidgets('without a first round, the turnout waits', (tester) async {
    await pumpSection(tester, trendsWith());

    expect(find.text('Pas encore de 1er tour.'), findsOneWidget);
    expect(find.text('Dernier 1er tour'), findsNothing);
    expect(find.text('Record'), findsNothing);
  });
}
