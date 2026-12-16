import 'dart:typed_data';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/data/repositories/results_repository.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/share_result.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/features/results/bloc/results_bloc.dart';
import 'package:votidien/ui/features/results/views/ranking.dart';
import 'package:votidien/ui/features/results/views/results_page.dart';
import 'package:votidien/ui/features/results/views/round_sections.dart';
import 'package:votidien/ui/features/results/views/winner_panel.dart';

import '../../../../helpers/fixtures.dart';
import '../../../../helpers/routed.dart';

class MockResultsBloc extends MockBloc<ResultsEvent, ResultsState>
    implements ResultsBloc {}

void main() {
  late MockResultsBloc bloc;

  Future<void> pumpView(
    WidgetTester tester,
    ResultsState state, {
    ShareSender? send,
  }) async {
    when(() => bloc.state).thenReturn(state);
    tester.view.physicalSize = const Size(1170, 8000);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      routed(
        BlocProvider<ResultsBloc>.value(
          value: bloc,
          child: ResultsView(
            day: '2027-01-11',
            send: send ?? _ignoreShare,
          ),
        ),
      ),
    );
  }

  ResultsLoaded loaded(DayResult result) {
    return ResultsLoaded(result: result, candidates: candidatesById);
  }

  setUp(() => bloc = MockResultsBloc());

  testWidgets('the page loads its day', (tester) async {
    final resultsRepository = MockResultsRepository();
    final candidateRepository = MockCandidateRepository();
    when(() => resultsRepository.getDay('2027-01-11')).thenAnswer(
      (_) async => const DayVotes(
        day: '2027-01-11',
        rounds: [
          RoundVotes(round: 2, votes: {'alix': 6, 'basile': 4}),
        ],
      ),
    );
    when(
      candidateRepository.getCandidatesById,
    ).thenAnswer((_) async => candidatesById);

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<ResultsRepository>.value(
            value: resultsRepository,
          ),
          RepositoryProvider<CandidateRepository>.value(
            value: candidateRepository,
          ),
        ],
        child: routed(const ResultsPage(day: '2027-01-11')),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Président du jour'), findsOneWidget);
  });

  testWidgets('shows a progress indicator while loading', (tester) async {
    await pumpView(tester, const ResultsLoading());

    expect(find.byType(LoadingView), findsOneWidget);
  });

  testWidgets('retries after a failure', (tester) async {
    await pumpView(tester, const ResultsFailure());

    await tester.tap(find.text('Réessayer'));

    verify(() => bloc.add(const ResultsRequested('2027-01-11'))).called(1);
  });

  testWidgets('the evening shows who wins', (tester) async {
    await pumpView(tester, loaded(closedDay));

    final panel = find.byType(WinnerPanel);
    expect(
      find.descendant(of: panel, matching: find.text('Président du jour')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: panel, matching: find.text('Alix Moreau')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: panel, matching: find.text(percentText(600))),
      findsOneWidget,
    );
    expect(
      find.descendant(of: panel, matching: find.text('lundi 11 janvier')),
      findsOneWidget,
    );
  });

  testWidgets('the panel leads back', (tester) async {
    when(() => bloc.state).thenReturn(loaded(closedDay));
    await tester.pumpWidget(
      routed(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (context) => BlocProvider<ResultsBloc>.value(
                  value: bloc,
                  child: const ResultsView(day: '2027-01-11'),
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

    await tester.tap(find.byTooltip('Retour'));
    await tester.pumpAndSettle();

    expect(find.text('Ouvrir'), findsOneWidget);
  });

  testWidgets('a candidate keeps their title', (tester) async {
    const result = DayResult(
      day: '2027-01-11',
      winnerId: 'camille',
      rounds: [
        RoundResult(
          round: 2,
          voters: 1,
          ranking: [
            Place(candidateId: 'camille', votes: 1, shareTenths: 1000),
          ],
        ),
      ],
    );

    await pumpView(tester, loaded(result));

    expect(find.text('Présidente du jour'), findsOneWidget);
    expect(find.byType(DuelSummary), findsNothing);
  });

  testWidgets('both rounds are listed with their voters', (tester) async {
    await pumpView(tester, loaded(closedDay));

    expect(find.text('2nd tour'), findsOneWidget);
    expect(find.text('1er tour'), findsOneWidget);
    expect(find.byType(DuelSummary), findsOneWidget);
    expect(find.text(votersText(10)), findsNWidgets(2));
    expect(find.text('Camille Aubert'), findsOneWidget);
  });

  testWidgets('no warning sits by the results', (tester) async {
    await pumpView(tester, loaded(closedDay));
    expect(find.textContaining('sondage'), findsNothing);

    await pumpView(tester, loaded(dayWithFirstRound));
    expect(find.byType(WinnerPanel), findsNothing);
    expect(find.textContaining('sondage'), findsNothing);
  });

  testWidgets('the duel stands face to face with its shares', (tester) async {
    await pumpView(tester, loaded(closedDay));

    final summary = find.byType(DuelSummary);
    for (final text in [
      percentText(600),
      percentText(400),
      'Alix Moreau',
      'Basile Renard',
    ]) {
      expect(
        find.descendant(of: summary, matching: find.text(text)),
        findsOneWidget,
      );
    }
    expect(find.byType(RankRow).evaluate(), hasLength(2));
  });

  testWidgets('the duel bar gives no flag colour to a side', (tester) async {
    await pumpView(tester, loaded(closedDay));

    final colors = [
      for (final box in tester.widgetList<DecoratedBox>(
        find.descendant(
          of: find.byType(DuelBar),
          matching: find.byType(DecoratedBox),
        ),
      ))
        (box.decoration as BoxDecoration).color,
    ];
    expect(colors, [baroBlue, baroBlueLight]);
  });

  testWidgets('a side of the duel opens no sheet', (tester) async {
    await pumpView(tester, loaded(closedDay));

    await tester.tap(
      find.descendant(
        of: find.byType(DuelSummary),
        matching: find.text('Basile Renard'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('page /'), findsNothing);
  });

  testWidgets('a side of the duel stays without its candidate', (tester) async {
    await pumpView(
      tester,
      ResultsLoaded(
        result: closedDay,
        candidates: {basile.id: basile},
      ),
    );

    expect(
      find.descendant(
        of: find.byType(DuelSummary),
        matching: find.text(percentText(600)),
      ),
      findsOneWidget,
    );
  });

  group('the first round', () {
    DayResult dayOf(RoundResult round) {
      return DayResult(day: '2027-01-12', winnerId: null, rounds: [round]);
    }

    testWidgets('puts the leader on a card, with the lead', (tester) async {
      await pumpView(tester, loaded(dayWithFirstRound));

      final card = find.byType(LeaderCard);
      for (final text in [
        'En tête',
        'Alix Moreau',
        percentText(600),
        "${pointsText(300)} d'écart avec Basile Renard",
      ]) {
        expect(
          find.descendant(of: card, matching: find.text(text)),
          findsOneWidget,
        );
      }
    });

    testWidgets('lists the others under the leader', (tester) async {
      await pumpView(tester, loaded(dayWithFirstRound));

      final rows = find.byType(RankRow);
      expect(rows, findsNWidgets(2));
      expect(
        find.descendant(of: rows.first, matching: find.text('Basile Renard')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: rows.last, matching: find.text(percentText(100))),
        findsOneWidget,
      );
    });

    testWidgets('sizes each bar on the leader', (tester) async {
      await pumpView(tester, loaded(dayWithFirstRound));

      final bars = tester.widgetList<FractionallySizedBox>(
        find.byType(FractionallySizedBox),
      );
      expect(bars.map((bar) => bar.widthFactor), [0.5, 1 / 6]);
    });

    testWidgets('a tap on the card opens no sheet', (tester) async {
      await pumpView(tester, loaded(dayWithFirstRound));

      await tester.tap(find.text('En tête'));
      await tester.pumpAndSettle();

      expect(find.textContaining('page /'), findsNothing);
    });

    testWidgets('names a tie as a tie', (tester) async {
      const round = RoundResult(
        round: 1,
        voters: 2,
        ranking: [
          Place(candidateId: 'alix', votes: 1, shareTenths: 500),
          Place(candidateId: 'basile', votes: 1, shareTenths: 500),
        ],
      );
      await pumpView(tester, loaded(dayOf(round)));

      expect(find.text('À égalité avec Basile Renard'), findsOneWidget);
    });

    testWidgets('a lone candidate leads over nobody', (tester) async {
      const round = RoundResult(
        round: 1,
        voters: 1,
        ranking: [Place(candidateId: 'alix', votes: 1, shareTenths: 1000)],
      );
      await pumpView(tester, loaded(dayOf(round)));

      expect(find.byType(LeaderCard), findsOneWidget);
      expect(find.textContaining("d'écart"), findsNothing);
    });

    testWidgets('nobody leads a round without votes', (tester) async {
      const round = RoundResult(
        round: 1,
        voters: 0,
        ranking: [
          Place(candidateId: 'alix', votes: 0, shareTenths: 0),
          Place(candidateId: 'basile', votes: 0, shareTenths: 0),
        ],
      );
      await pumpView(tester, loaded(dayOf(round)));

      expect(find.byType(LeaderCard), findsNothing);
      expect(find.byType(RankRow), findsNWidgets(2));
    });

    testWidgets('a candidate missing from the list gets no row', (
      tester,
    ) async {
      await pumpView(
        tester,
        ResultsLoaded(
          result: dayWithFirstRound,
          candidates: {alix.id: alix},
        ),
      );

      expect(find.byType(LeaderCard), findsOneWidget);
      expect(find.byType(RankRow), findsNothing);
    });
  });

  testWidgets('a day without a winner has a plain title', (tester) async {
    await pumpView(tester, loaded(dayWithFirstRound));

    expect(find.text('Résultats'), findsOneWidget);
    expect(find.text('mardi 12 janvier'), findsOneWidget);
    expect(find.text('Partager'), findsNothing);
    expect(find.byType(DuelSummary), findsNothing);
  });

  testWidgets('a round says how many voted blank', (tester) async {
    const blankDay = DayResult(
      day: '2027-01-12',
      winnerId: null,
      rounds: [
        RoundResult(
          round: 1,
          voters: 10,
          blankVotes: 3,
          ranking: [
            Place(candidateId: 'alix', votes: 7, shareTenths: 1000),
          ],
        ),
      ],
    );

    await pumpView(tester, loaded(blankDay));

    expect(find.text(blankText(3, 10)), findsOneWidget);
  });

  testWidgets('a candidate opens no sheet', (tester) async {
    await pumpView(tester, loaded(dayWithFirstRound));

    await tester.tap(find.text('Basile Renard'));
    await tester.pumpAndSettle();

    expect(find.textContaining('page /'), findsNothing);
  });

  testWidgets('the shared image carries the winner in its text', (
    tester,
  ) async {
    Uint8List? image;
    String? text;
    await pumpView(
      tester,
      loaded(closedDay),
      send: (bytes, sent) async {
        image = bytes;
        text = sent;
      },
    );

    // The capture runs in real time, and takes longer on a busy machine.
    await tester.runAsync(() async {
      await tester.tap(find.text('Partager'));
      for (var waited = 0; text == null && waited < 100; waited++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    });

    expect(image, isNotEmpty);
    expect(
      text,
      'Président du jour : Alix Moreau, ${percentText(600)}.',
    );
  });
}

Future<void> _ignoreShare(Uint8List image, String text) async {}
