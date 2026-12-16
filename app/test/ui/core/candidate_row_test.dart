import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/candidate_row.dart';
import 'package:votidien/ui/core/one_line_name.dart';
import 'package:votidien/ui/core/party_logo.dart';
import 'package:votidien/ui/core/portrait.dart';
import 'package:votidien/ui/core/theme.dart';

import '../../helpers/fixtures.dart';

void main() {
  Widget screen(Widget child) => themed(Scaffold(body: child));

  group('CandidateRow', () {
    testWidgets('shows the photo, the name, the party and what follows', (
      tester,
    ) async {
      var tapped = 0;
      await tester.pumpWidget(
        screen(
          CandidateRow(
            candidate: alix,
            trailing: const Text('52 %'),
            onTap: () => tapped += 1,
          ),
        ),
      );

      expect(find.byType(Portrait), findsOneWidget);
      expect(find.text('Alix Moreau'), findsOneWidget);
      expect(find.text('Parti alix'), findsOneWidget);
      expect(find.byType(PartyLogo), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('52 %')).dx,
        greaterThan(tester.getTopLeft(find.text('Alix Moreau')).dx),
      );

      await tester.tap(find.text('Alix Moreau'));
      expect(tapped, 1);
    });

    testWidgets('has nothing after the name unless given', (tester) async {
      await tester.pumpWidget(screen(CandidateRow(candidate: alix)));

      expect(find.text('Alix Moreau'), findsOneWidget);
      expect(find.text('52 %'), findsNothing);
    });
  });

  group('CandidateName', () {
    testWidgets('keeps the name on one line, in blue over the muted party', (
      tester,
    ) async {
      await tester.pumpWidget(screen(CandidateName(candidate: alix)));

      expect(find.byType(OneLineName), findsOneWidget);
      expect(find.byType(TwoLineName), findsNothing);
      expect(
        tester.widget<Text>(find.text('Alix Moreau')).style?.color,
        baroBlue,
      );
      expect(
        tester.widget<Text>(find.text('Parti alix')).style?.color,
        baroMuted,
      );
      expect(find.byType(PartyLogo), findsOneWidget);
    });

    testWidgets('puts the first name over the family name, as on the ballot', (
      tester,
    ) async {
      await tester.pumpWidget(
        screen(CandidateName(candidate: alix, twoLines: true)),
      );

      expect(find.byType(TwoLineName), findsOneWidget);
      expect(find.text('Alix'), findsOneWidget);
      expect(find.text('Moreau'), findsOneWidget);
      expect(find.text('Parti alix'), findsOneWidget);
    });

    testWidgets('takes the colours of its ground', (tester) async {
      await tester.pumpWidget(
        screen(
          CandidateName(
            candidate: alix,
            nameColor: baroWhite,
            partyColor: baroLine,
          ),
        ),
      );

      expect(
        tester.widget<Text>(find.text('Alix Moreau')).style?.color,
        baroWhite,
      );
      expect(
        tester.widget<Text>(find.text('Parti alix')).style?.color,
        baroLine,
      );
    });
  });

  test('a name has the colour it is given', () {
    expect(candidateNameStyle(baroRed).color, baroRed);
  });
}
