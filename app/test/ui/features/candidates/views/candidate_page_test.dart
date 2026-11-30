import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/data/repositories/results_repository.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/candidate_record.dart';
import 'package:votidien/domain/models/shifts.dart';
import 'package:votidien/domain/use_cases/compute_candidate_record.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/share_chart.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/features/candidates/bloc/candidate_bloc.dart';
import 'package:votidien/ui/features/candidates/views/candidate_page.dart';
import 'package:votidien/ui/features/candidates/views/candidate_results.dart';

import '../../../../helpers/fake_link_launcher.dart';
import '../../../../helpers/fixtures.dart';
import '../../../../helpers/routed.dart';

class MockCandidateBloc extends MockBloc<CandidateEvent, CandidateState>
    implements CandidateBloc {}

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

void main() {
  late MockCandidateBloc bloc;

  CandidateLoaded sheet(String id, CandidateRecord record) {
    return CandidateLoaded(
      candidate: candidatesById[id]!,
      record: record,
      candidates: candidatesById,
    );
  }

  final alixRecord = computeCandidateRecord(
    'alix',
    const [closedDay],
    shiftsOfDay,
    candidatesById,
  );

  Future<void> pumpView(WidgetTester tester, CandidateState state) async {
    // A phone, tall enough for the whole sheet.
    tester.view.physicalSize = const Size(1170, 4000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    when(() => bloc.state).thenReturn(state);
    await tester.pumpWidget(
      routed(
        BlocProvider<CandidateBloc>.value(
          value: bloc,
          child: const CandidateView(),
        ),
      ),
    );
    await tester.pump();
  }

  setUp(() => bloc = MockCandidateBloc());

  test('a rank reads as in French', () {
    expect(rankText(1), '1er');
    expect(rankText(3), '3e');
  });

  testWidgets('the page loads the candidate on its own', (tester) async {
    final results = MockResultsRepository();
    final candidates = MockCandidateRepository();
    when(results.getHistory).thenAnswer((_) async => const [closedDay]);
    when(results.getShifts).thenAnswer((_) async => shiftsOfDay);
    when(
      candidates.getCandidatesById,
    ).thenAnswer((_) async => candidatesById);

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<ResultsRepository>.value(value: results),
          RepositoryProvider<CandidateRepository>.value(value: candidates),
        ],
        child: routed(const CandidatePage(id: 'alix')),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Moreau'), findsOneWidget);
    expect(find.text('Dernier 1er tour'), findsOneWidget);
  });

  testWidgets('shows a progress indicator while loading', (tester) async {
    await pumpView(tester, const CandidateLoading());

    expect(find.byType(LoadingView), findsOneWidget);
    expect(find.byTooltip('Retour'), findsOneWidget);
  });

  testWidgets('retries after a failure', (tester) async {
    await pumpView(tester, const CandidateFailure());
    expect(find.byTooltip('Retour'), findsOneWidget);

    await tester.tap(find.text('Réessayer'));

    verify(() => bloc.add(const CandidateRequested())).called(1);
  });

  testWidgets('coming back to the app refreshes the sheet', (tester) async {
    await pumpView(tester, const CandidateLoading());

    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);

    verify(() => bloc.add(const CandidateRequested())).called(1);
  });

  testWidgets('an unknown candidate says so, with a way back', (tester) async {
    await pumpView(tester, const CandidateMissing());

    expect(find.text('Candidat introuvable'), findsOneWidget);
    expect(find.byTooltip('Retour'), findsOneWidget);
  });

  testWidgets('the top shows who they are, and leads to the programme', (
    tester,
  ) async {
    final launcher = FakeLinkLauncher();
    UrlLauncherPlatform.instance = launcher;
    await pumpView(tester, sheet('alix', alixRecord));

    expect(find.text('Alix'), findsOneWidget);
    expect(find.text('Moreau'), findsOneWidget);
    expect(find.text('Parti alix'), findsOneWidget);

    await tester.tap(find.text('Voir son programme'));
    await tester.pump();

    expect(launcher.opened, 'https://example.org/alix');
    expect(launcher.mode, PreferredLaunchMode.externalApplication);
  });

  testWidgets('the back button leaves the sheet', (tester) async {
    when(() => bloc.state).thenReturn(sheet('alix', alixRecord));
    await tester.pumpWidget(
      routed(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => context.push('/vote'),
            child: const Text('Ouvrir'),
          ),
        ),
        extra: BlocProvider<CandidateBloc>.value(
          value: bloc,
          child: const CandidateView(),
        ),
      ),
    );
    await tester.tap(find.text('Ouvrir'));
    await tester.pumpAndSettle();
    expect(find.byType(CandidateView), findsOneWidget);

    await tester.tap(find.byTooltip('Retour'));
    await tester.pumpAndSettle();

    expect(find.byType(CandidateView), findsNothing);
    expect(find.text('Ouvrir'), findsOneWidget);
  });

  testWidgets('the evenings: last first round, curve, duels and wins', (
    tester,
  ) async {
    await pumpView(tester, sheet('alix', alixRecord));

    expect(find.text('Sur Votidien'), findsOneWidget);
    expect(find.text('${percentText(600)} · 1er'), findsOneWidget);
    expect(find.text('lundi 11 janvier, ${votersText(10)}'), findsOneWidget);
    expect(find.byType(ShareChart), findsOneWidget);
    expect(find.text('Qualifié pour le 2nd tour'), findsOneWidget);
    expect(find.text('Président du jour'), findsOneWidget);
    expect(find.text(countText(1, 'soir', 'soirs')), findsNWidgets(2));
  });

  testWidgets('a woman is a qualified candidate and a présidente', (
    tester,
  ) async {
    final record = computeCandidateRecord(
      'camille',
      const [closedDay],
      shiftsOfDay,
      candidatesById,
    );
    await pumpView(tester, sheet('camille', record));

    expect(find.text('Qualifiée pour le 2nd tour'), findsOneWidget);
    expect(find.text('Présidente du jour'), findsOneWidget);
    expect(find.text('${percentText(100)} · 3e'), findsOneWidget);
  });

  testWidgets('a share with no rank stands alone', (tester) async {
    await pumpView(
      tester,
      sheet(
        'alix',
        const CandidateRecord(
          latest: RoundPlace(
            day: '2027-01-11',
            shareTenths: 0,
            rank: null,
            voters: 10,
          ),
          evenings: ['2027-01-11'],
          shares: [0],
          duels: 0,
          duelEvenings: 1,
          wins: 0,
          flowsDay: null,
          stayed: null,
          departures: [],
          arrivals: 0,
          loyalty: null,
        ),
      ),
    );

    expect(find.text(percentText(0)), findsOneWidget);
  });

  testWidgets('before any result, it says so', (tester) async {
    await pumpView(tester, sheet('alix', nothing));

    expect(find.text('Pas encore de résultats.'), findsOneWidget);
    expect(find.text('Pas encore de mouvement.'), findsOneWidget);
    expect(find.byType(ShareChart), findsNothing);
  });

  testWidgets('the voters who left, each with their number', (tester) async {
    await pumpView(tester, sheet('alix', alixRecord));

    expect(find.text("D'un vote à l'autre"), findsOneWidget);
    expect(
      find.text(
        'Le lundi 11 janvier, au 1er tour, comparé au vote précédent '
        'de chacun.',
      ),
      findsOneWidget,
    );
    expect(find.text('Basile Renard'), findsOneWidget);
    expect(find.text('${votersText(12)} partis vers lui'), findsOneWidget);
    expect(find.text(percentText(120)), findsOneWidget);
    expect(find.text('Fidèles'), findsOneWidget);
    expect(
      find.text('30 sur ${votersText(40)}, sans jamais changer'),
      findsOneWidget,
    );
  });

  testWidgets('who stayed, who came, and the rest together', (tester) async {
    VoterFlow flow(String to, int voters) => VoterFlow(
      fromId: 'camille',
      toId: to,
      voters: voters,
      shareTenths: voters * 10,
    );
    final many = {
      ...candidatesById,
      for (final id in ['d', 'e', 'f', 'g', 'h', 'i'])
        id: candidate(id, sex: id == 'd' ? Sex.female : Sex.male),
    };
    final record = CandidateRecord(
      latest: null,
      evenings: const [],
      shares: const [],
      duels: 0,
      duelEvenings: 0,
      wins: 0,
      flowsDay: '2027-01-11',
      stayed: flow('camille', 30),
      departures: [
        for (final (index, id) in ['d', 'e', 'f', 'g', 'h', 'i'].indexed)
          flow(id, 10 - index),
      ],
      arrivals: 7,
      loyalty: null,
    );
    await pumpView(
      tester,
      CandidateLoaded(
        candidate: camille,
        record: record,
        candidates: many,
      ),
    );

    expect(find.text('Restés avec elle'), findsOneWidget);
    expect(find.text('${votersText(10)} partis vers elle'), findsOneWidget);
    expect(find.text("Vers d'autres candidats"), findsOneWidget);
    expect(find.text('Nom i'), findsNothing);
    expect(find.text("Venus d'autres candidats"), findsOneWidget);
    expect(find.text('${votersText(7)} vers elle'), findsOneWidget);
    expect(find.text(signedText(7)), findsOneWidget);
  });
}
