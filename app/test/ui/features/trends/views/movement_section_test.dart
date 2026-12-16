import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/shifts.dart';
import 'package:votidien/domain/models/trends.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/features/trends/bloc/trends_bloc.dart';
import 'package:votidien/ui/features/trends/views/movement_section.dart';

import '../../../../helpers/fixtures.dart';

class MockTrendsBloc extends MockBloc<TrendsEvent, TrendsState>
    implements TrendsBloc {}

const noShifts = Shifts(day: null, daily: [], transfers: [], loyalty: []);

const turnover = Turnover(changed: 124, voters: 1000, shareTenths: 124);
const gainer = Balance(candidateId: 'basile', arrived: 52, left: 18);
const loser = Balance(candidateId: 'alix', arrived: 3, left: 24);

Trends trendsWith({
  Turnover? turnover,
  Balance? gainer,
  Balance? loser,
  Shifts shifts = noShifts,
}) {
  return Trends(
    days: 12,
    evenings: 10,
    wins: const [],
    currentStreak: null,
    recordStreak: null,
    duels: const [],
    week: null,
    turnout: null,
    turnover: turnover,
    gainer: gainer,
    loser: loser,
    shifts: shifts,
  );
}

void main() {
  late MockTrendsBloc bloc;

  setUp(() => bloc = MockTrendsBloc());

  Future<void> pumpSection(
    WidgetTester tester,
    Trends trends, {
    FlowMeasure measure = FlowMeasure.daily,
    Map<String, Candidate>? candidates,
  }) {
    return tester.pumpWidget(
      themed(
        BlocProvider<TrendsBloc>.value(
          value: bloc,
          child: Scaffold(
            body: SingleChildScrollView(
              child: MovementSection(
                trends: trends,
                candidates: candidates ?? candidatesById,
                measure: measure,
              ),
            ),
          ),
        ),
      ),
    );
  }

  void expectChosen(WidgetTester tester, String chip, {required bool chosen}) {
    expect(
      tester.getSemantics(find.text(chip)),
      isSemantics(label: chip, isButton: true, isSelected: chosen),
    );
  }

  testWidgets('the turnover counts voters, never one person', (tester) async {
    await pumpSection(tester, trendsWith(turnover: turnover));

    expect(find.text('Mouvements'), findsOneWidget);
    expect(find.text('Ont changé de candidat'), findsOneWidget);
    expect(
      find.text('124 sur ${votersText(1000)}, depuis leur dernier vote'),
      findsOneWidget,
    );
    expect(find.text(percentText(124)), findsOneWidget);
  });

  testWidgets('the balance of the day shows who gains and who loses', (
    tester,
  ) async {
    await pumpSection(
      tester,
      trendsWith(turnover: turnover, gainer: gainer, loser: loser),
    );

    expect(find.text('Basile Renard'), findsOneWidget);
    expect(
      find.text(
        'Votants : ${countText(52, 'arrivé', 'arrivés')}, '
        '${countText(18, 'parti', 'partis')}',
      ),
      findsOneWidget,
    );
    expect(find.text(signedText(34)), findsOneWidget);
    expect(find.text('Alix Moreau'), findsOneWidget);
    expect(find.text(signedText(-21)), findsOneWidget);
    expect(find.text('Pas encore de mouvement.'), findsNothing);
  });

  testWidgets('without movement, every indicator says what it waits for', (
    tester,
  ) async {
    await pumpSection(tester, trendsWith());

    expect(find.text('Pas encore de mouvement.'), findsNWidgets(2));
    expect(find.text('Ont changé de candidat'), findsNothing);
    expect(
      find.text('Pas encore assez de votes pour cette mesure.'),
      findsOneWidget,
    );
  });

  testWidgets('a candidate missing from the list is skipped', (tester) async {
    await pumpSection(
      tester,
      trendsWith(gainer: gainer, loser: loser, shifts: shiftsOfDay),
      candidates: {alix.id: alix},
    );

    expect(find.text('Alix Moreau'), findsOneWidget);
    expect(find.text('Basile Renard'), findsNothing);
    expect(find.textContaining('vers'), findsNothing);
    expect(
      find.text('Pas encore assez de votes pour cette mesure.'),
      findsOneWidget,
    );
  });

  testWidgets('the three measures are offered, the shown one chosen', (
    tester,
  ) async {
    await pumpSection(tester, trendsWith(shifts: shiftsOfDay));

    expectChosen(tester, 'Jour', chosen: true);
    expectChosen(tester, '1er au 2nd tour', chosen: false);
    expectChosen(tester, 'Fidélité', chosen: false);
    expect(
      find.text(
        "Ce que font aujourd'hui les électeurs de chaque candidat d'hier.",
      ),
      findsOneWidget,
    );
  });

  testWidgets('a measure can be chosen', (tester) async {
    await pumpSection(tester, trendsWith(shifts: shiftsOfDay));

    await tester.tap(find.text('Fidélité'));

    verify(
      () => bloc.add(const TrendsMeasureSelected(FlowMeasure.loyalty)),
    ).called(1);
  });

  testWidgets('the day shows its own flows', (tester) async {
    await pumpSection(tester, trendsWith(shifts: shiftsOfDay));

    expect(find.text('Alix Moreau vers Basile Renard'), findsOneWidget);
    expect(find.text('Camille Aubert vers Alix Moreau'), findsNothing);
    expect(find.text('30 sur ${votersText(40)}'), findsNothing);
    expect(
      find.text('Pas encore assez de votes pour cette mesure.'),
      findsNothing,
    );
  });

  testWidgets('the transfers show their own flows', (tester) async {
    await pumpSection(
      tester,
      trendsWith(shifts: shiftsOfDay),
      measure: FlowMeasure.transfers,
    );

    expectChosen(tester, 'Jour', chosen: false);
    expectChosen(tester, '1er au 2nd tour', chosen: true);
    expect(
      find.text('Où vont les voix des candidats éliminés du jour.'),
      findsOneWidget,
    );
    expect(find.text('Camille Aubert vers Alix Moreau'), findsOneWidget);
    expect(find.text('Alix Moreau vers Basile Renard'), findsNothing);
    expect(find.text('30 sur ${votersText(40)}'), findsNothing);
  });

  testWidgets('the loyalty shows the loyal voters', (tester) async {
    await pumpSection(
      tester,
      trendsWith(shifts: shiftsOfDay),
      measure: FlowMeasure.loyalty,
    );

    expectChosen(tester, 'Fidélité', chosen: true);
    expect(
      find.text("Part des votants qui n'ont jamais changé de candidat."),
      findsOneWidget,
    );
    expect(find.text('30 sur ${votersText(40)}'), findsOneWidget);
    expect(find.text(percentText(750)), findsOneWidget);
    expect(find.textContaining('vers'), findsNothing);
  });
}
