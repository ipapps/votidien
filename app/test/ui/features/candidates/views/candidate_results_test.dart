import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/candidate_record.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/share_chart.dart';
import 'package:votidien/ui/features/candidates/views/candidate_results.dart';
import 'package:votidien/ui/features/trends/views/trend_rows.dart';

import '../../../../helpers/fixtures.dart';

const nothing = CandidateRecord(
  latest: null,
  evenings: [],
  shares: [],
  duels: 0,
  duelEvenings: 0,
  wins: 0,
  flowsDay: null,
  stayed: null,
  departures: [],
  arrivals: 0,
  loyalty: null,
);

/// Two closed evenings: third on the last one, in the duel once, never won.
CandidateRecord record({int? rank = 3}) {
  return CandidateRecord(
    latest: RoundPlace(
      day: '2027-01-11',
      shareTenths: 215,
      rank: rank,
      voters: 1200,
    ),
    evenings: const ['2027-01-10', '2027-01-11'],
    shares: const [180, 215],
    duels: 1,
    duelEvenings: 2,
    wins: 0,
    flowsDay: null,
    stayed: null,
    departures: const [],
    arrivals: 0,
    loyalty: null,
  );
}

void main() {
  Future<void> pumpResults(
    WidgetTester tester,
    Candidate who,
    CandidateRecord record,
  ) async {
    // A phone, tall enough for the chart and every row.
    tester.view.physicalSize = const Size(1170, 4000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      themed(
        Scaffold(
          body: SingleChildScrollView(
            child: CandidateResults(
              candidate: who,
              record: record,
              candidates: candidatesById,
            ),
          ),
        ),
      ),
    );
  }

  group('a rank', () {
    test('the first is « 1er »', () {
      expect(rankText(1), '1er');
    });

    test('the others take « e »', () {
      expect(rankText(2), '2e');
      expect(rankText(3), '3e');
    });
  });

  testWidgets('before any result, it says so, with no curve and no row', (
    tester,
  ) async {
    await pumpResults(tester, alix, nothing);

    expect(find.text('Sur Votidien'), findsOneWidget);
    expect(find.text('Pas encore de résultats.'), findsOneWidget);
    expect(find.byType(ShareChart), findsNothing);
    expect(find.byType(TrendRow), findsNothing);
  });

  testWidgets('the last first round gives its share, its rank and its day', (
    tester,
  ) async {
    await pumpResults(tester, alix, record());

    expect(find.text('Sur Votidien'), findsOneWidget);
    expect(find.text('Pas encore de résultats.'), findsNothing);
    expect(find.text('Dernier 1er tour'), findsOneWidget);
    expect(find.text('${percentText(215)} · 3e'), findsOneWidget);
    expect(
      find.text('lundi 11 janvier, ${votersText(1200)}'),
      findsOneWidget,
    );
  });

  testWidgets('a first place reads « 1er »', (tester) async {
    await pumpResults(tester, alix, record(rank: 1));

    expect(find.text('${percentText(215)} · 1er'), findsOneWidget);
  });

  testWidgets('a share with no rank stands alone', (tester) async {
    await pumpResults(tester, alix, record(rank: null));

    expect(find.text(percentText(215)), findsOneWidget);
    expect(find.textContaining('·'), findsNothing);
  });

  testWidgets('the curve draws their share, one point per evening', (
    tester,
  ) async {
    await pumpResults(tester, alix, record());

    expect(find.text('Sa part au 1er tour, soir après soir'), findsOneWidget);
    final chart = tester.widget<ShareChart>(find.byType(ShareChart));
    expect(chart.lines, hasLength(1));
    expect(chart.lines.single.label, 'Alix Moreau');
    expect(chart.lines.single.shares, [180, 215]);
    expect(chart.labels, ['10/01', '11/01']);
    expect(
      chart.description,
      'De 18,0\u00A0% le dimanche 10 janvier à 21,5\u00A0% le lundi '
      '11 janvier, au plus haut 21,5\u00A0%, au plus bas 18,0\u00A0%.',
    );
  });

  group('the curve in words', () {
    test('one evening is said alone', () {
      expect(
        curveText(['2027-01-11'], [215]),
        '21,5\u00A0% le lundi 11 janvier.',
      );
    });

    test('several evenings give the ends, the highest and the lowest', () {
      expect(
        curveText(
          ['2027-01-10', '2027-01-11', '2027-01-12', '2027-01-13'],
          [200, 250, 120, 150],
        ),
        'De 20,0\u00A0% le dimanche 10 janvier à 15,0\u00A0% le mercredi '
        '13 janvier, au plus haut 25,0\u00A0%, au plus bas 12,0\u00A0%.',
      );
    });

    test('a share with no evening is left out', () {
      expect(
        curveText(['2027-01-11'], [215, 300]),
        '21,5\u00A0% le lundi 11 janvier.',
      );
    });

    test('no evening, no words', () {
      expect(curveText([], []), '');
    });
  });

  testWidgets('a man is qualified, and a président', (tester) async {
    await pumpResults(tester, alix, record());

    expect(find.text('Qualifié pour le 2nd tour'), findsOneWidget);
    expect(find.text('Qualifiée pour le 2nd tour'), findsNothing);
    expect(
      find.text(
        'Sur ${countText(2, 'soir', 'soirs')} de duel depuis le '
        'lancement',
      ),
      findsOneWidget,
    );
    expect(find.text(countText(1, 'soir', 'soirs')), findsOneWidget);
    expect(find.text('Président du jour'), findsOneWidget);
    expect(find.text('Depuis le lancement'), findsOneWidget);
    expect(find.text(countText(0, 'soir', 'soirs')), findsOneWidget);
  });

  testWidgets('a woman is qualified, and a présidente', (tester) async {
    await pumpResults(tester, camille, record());

    expect(find.text('Qualifiée pour le 2nd tour'), findsOneWidget);
    expect(find.text('Qualifié pour le 2nd tour'), findsNothing);
    expect(find.text('Présidente du jour'), findsOneWidget);
  });
}
