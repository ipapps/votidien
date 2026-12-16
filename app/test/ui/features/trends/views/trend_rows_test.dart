import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/shifts.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/portrait.dart';
import 'package:votidien/ui/features/trends/views/trend_rows.dart';

import '../../../../helpers/fixtures.dart';

void main() {
  Future<void> pumpRow(WidgetTester tester, Widget row) {
    return tester.pumpWidget(
      themed(Scaffold(body: Column(children: [row]))),
    );
  }

  testWidgets('a row shows what it is about, its context and its figure', (
    tester,
  ) async {
    await pumpRow(
      tester,
      const TrendRow(
        title: 'Record',
        detail: 'Votants du samedi 9 janvier',
        value: '1 512',
      ),
    );

    expect(find.text('Record'), findsOneWidget);
    expect(find.text('Votants du samedi 9 janvier'), findsOneWidget);
    expect(find.text('1 512'), findsOneWidget);
    expect(find.byType(Portrait), findsNothing);
  });

  testWidgets('a row about a candidate shows the portrait and the name', (
    tester,
  ) async {
    await pumpRow(
      tester,
      TrendRow.candidate(
        candidate: alix,
        detail: 'soirées gagnées sur 10',
        value: '7',
      ),
    );

    expect(find.byType(Portrait), findsOneWidget);
    expect(find.text('Alix Moreau'), findsOneWidget);
    expect(find.text('soirées gagnées sur 10'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
  });

  testWidgets('a label names its indicator', (tester) async {
    await pumpRow(tester, const TrendLabel('Participation'));

    expect(find.text('Participation'), findsOneWidget);
  });

  testWidgets('a note says its sentence', (tester) async {
    await pumpRow(tester, const TrendNote('Pas encore de 1er tour.'));

    expect(find.text('Pas encore de 1er tour.'), findsOneWidget);
  });

  testWidgets('a flow goes from one portrait to the other', (tester) async {
    await pumpRow(
      tester,
      FlowRow(flow: voterFlow, from: alix, to: basile),
    );

    expect(find.text('Alix Moreau vers Basile Renard'), findsOneWidget);
    expect(find.text(votersText(12)), findsOneWidget);
    expect(find.text(percentText(120)), findsOneWidget);
    expect(find.byType(Portrait), findsNWidgets(2));
    expect(find.byIcon(Icons.arrow_forward), findsOneWidget);
  });

  testWidgets('voters who stayed are named so', (tester) async {
    const stayed = VoterFlow(
      fromId: 'basile',
      toId: 'basile',
      voters: 40,
      shareTenths: 800,
    );

    await pumpRow(
      tester,
      FlowRow(flow: stayed, from: basile, to: basile),
    );

    expect(find.text('Basile Renard, sans changement'), findsOneWidget);
    expect(find.textContaining('vers'), findsNothing);
    expect(find.text(percentText(800)), findsOneWidget);
  });

  testWidgets('the loyalty counts the voters who never changed', (
    tester,
  ) async {
    const loyalty = Loyalty(
      candidateId: 'alix',
      loyal: 30,
      voters: 40,
      shareTenths: 750,
    );

    await pumpRow(
      tester,
      LoyaltyRow(loyalty: loyalty, candidate: alix),
    );

    expect(find.byType(Portrait), findsOneWidget);
    expect(find.text('Alix Moreau'), findsOneWidget);
    expect(find.text('30 sur ${votersText(40)}'), findsOneWidget);
    expect(find.text(percentText(750)), findsOneWidget);
  });
}
