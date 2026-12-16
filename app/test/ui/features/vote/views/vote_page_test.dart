import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/data/repositories/reminder_repository.dart';
import 'package:votidien/data/repositories/today_repository.dart';
import 'package:votidien/data/repositories/vote_repository.dart';
import 'package:votidien/domain/models/ballot_choice.dart';
import 'package:votidien/ui/core/candidate_row.dart';
import 'package:votidien/ui/core/dashed_line.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/features/vote/bloc/vote_bloc.dart';
import 'package:votidien/ui/features/vote/views/ballot.dart';
import 'package:votidien/ui/features/vote/views/vote_page.dart';
import 'package:votidien/ui/features/vote/views/voted_view.dart';

import '../../../../helpers/fake_link_launcher.dart';
import '../../../../helpers/fixtures.dart';
import '../../../../helpers/routed.dart';

class MockVoteBloc extends MockBloc<VoteEvent, VoteState> implements VoteBloc {}

void main() {
  late MockVoteBloc bloc;

  VoteBallot ballot({
    int round = 1,
    BallotChoice? lastChoice,
    String? pickedId,
    bool blankPicked = false,
    bool submitting = false,
    bool problem = false,
    bool withDeadline = true,
    bool renew = false,
    bool renewalRunning = false,
  }) {
    return VoteBallot(
      day: '2027-01-12',
      round: round,
      closesAt: '18:00',
      deadline: withDeadline
          ? DateTime.now().add(const Duration(hours: 1))
          : null,
      candidates: [alix, basile],
      lastChoice: lastChoice,
      pickedId: pickedId,
      blankPicked: blankPicked,
      submitting: submitting,
      problem: problem,
      renew: renew,
      renewalRunning: renewalRunning,
    );
  }

  Future<void> pumpView(
    WidgetTester tester,
    VoteState state, {
    Object? popResult,
  }) async {
    when(() => bloc.state).thenReturn(state);
    await tester.pumpWidget(
      routed(
        popResult: popResult,
        BlocProvider<VoteBloc>.value(value: bloc, child: const VoteView()),
      ),
    );
    await tester.pump();
  }

  setUp(() => bloc = MockVoteBloc());

  testWidgets('the page opens the ballot on its own', (tester) async {
    final todayRepository = MockTodayRepository();
    when(todayRepository.getToday).thenAnswer((_) async => today());

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<TodayRepository>.value(value: todayRepository),
          RepositoryProvider<CandidateRepository>.value(
            value: MockCandidateRepository(),
          ),
          RepositoryProvider<VoteRepository>.value(value: MockVoteRepository()),
          RepositoryProvider<ReminderRepository>.value(
            value: MockReminderRepository(),
          ),
        ],
        child: routed(VotePage(key: UniqueKey())),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Vote fermé'), findsOneWidget);
  });

  testWidgets('shows a progress indicator while loading', (tester) async {
    await pumpView(tester, const VoteLoading());

    expect(find.byType(LoadingView), findsOneWidget);
  });

  testWidgets('retries after a failure', (tester) async {
    await pumpView(tester, const VoteFailure());

    await tester.tap(find.text('Réessayer'));

    verify(() => bloc.add(const VoteStarted())).called(1);
  });

  group('after the ballot', () {
    testWidgets('a closed round leads back home', (tester) async {
      when(() => bloc.state).thenReturn(const VoteClosed());
      await tester.pumpWidget(
        routed(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => context.push('/vote'),
              child: const Text('Ouvrir'),
            ),
          ),
          extra: BlocProvider<VoteBloc>.value(
            value: bloc,
            child: const VoteView(),
          ),
        ),
      );
      await tester.tap(find.text('Ouvrir'));
      await tester.pumpAndSettle();

      await tester.tap(find.text("Retour à l'accueil"));
      await tester.pumpAndSettle();

      expect(find.text('Ouvrir'), findsOneWidget);
    });

    testWidgets('a known vote is named', (tester) async {
      await pumpView(
        tester,
        VoteAlreadyCast(round: 1, closesAt: '18:00', choice: alix),
      );

      expect(
        find.text(
          'Votre vote pour Alix Moreau est enregistré. Résultats à 18h.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a blank vote from this phone says so', (tester) async {
      await pumpView(
        tester,
        const VoteAlreadyCast(
          round: 1,
          closesAt: '18:00',
          choice: null,
          blank: true,
        ),
      );

      expect(
        find.text('Votre vote blanc est enregistré. Résultats à 18h.'),
        findsOneWidget,
      );
    });

    testWidgets('a vote from elsewhere is not', (tester) async {
      await pumpView(
        tester,
        const VoteAlreadyCast(round: 1, closesAt: '18:00', choice: null),
      );

      expect(
        find.text(
          'Votre vote de ce tour est déjà enregistré. Résultats à 18h.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('the vote turns the screen blue', (tester) async {
      await pumpView(
        tester,
        const VoteDone(
          closesAt: '18:00',
          renewing: false,
          offersReminders: false,
        ),
      );

      expect(find.text('A voté'), findsOneWidget);
      expect(find.text('Résultats à 18h'), findsOneWidget);
      expect(find.textContaining('reconduit'), findsNothing);
    });

    testWidgets('the blue screen leads back home', (tester) async {
      when(
        () => bloc.state,
      ).thenReturn(
        const VoteDone(
          closesAt: '18:00',
          renewing: false,
          offersReminders: false,
        ),
      );
      await tester.pumpWidget(
        routed(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => context.push('/vote'),
              child: const Text('Ouvrir'),
            ),
          ),
          extra: BlocProvider<VoteBloc>.value(
            value: bloc,
            child: const VoteView(),
          ),
        ),
      );
      await tester.tap(find.text('Ouvrir'));
      await tester.pumpAndSettle();

      await tester.tap(find.text("Retour à l'accueil"));
      await tester.pumpAndSettle();

      expect(find.text('Ouvrir'), findsOneWidget);
    });

    testWidgets('reminders are offered after the vote', (tester) async {
      await pumpView(
        tester,
        const VoteDone(
          closesAt: '18:00',
          renewing: false,
          offersReminders: true,
        ),
      );

      await tester.tap(find.text('Me prévenir à chaque rendez-vous'));

      verify(() => bloc.add(const VoteRemindersRequested())).called(1);
    });

    testWidgets('no offer once they are on', (tester) async {
      await pumpView(
        tester,
        const VoteDone(
          closesAt: '18:00',
          renewing: false,
          offersReminders: false,
        ),
      );

      expect(find.text('Me prévenir à chaque rendez-vous'), findsNothing);
    });

    testWidgets('a renewal is confirmed', (tester) async {
      await pumpView(
        tester,
        const VoteDone(
          closesAt: '18:00',
          renewing: true,
          offersReminders: false,
        ),
      );

      expect(find.textContaining('reconduit'), findsOneWidget);
    });
  });

  group('the last vote', () {
    double topOf(WidgetTester tester, Finder finder) {
      return tester.getTopLeft(finder).dy;
    }

    testWidgets('comes first, under its title, set apart from the rest', (
      tester,
    ) async {
      await pumpView(
        tester,
        ballot(lastChoice: const CandidateChoice('basile')),
      );

      final title = topOf(tester, find.text('Votre dernier vote'));
      final last = topOf(tester, find.text('Renard'));
      final line = topOf(tester, find.byType(DashedLine));
      final rest = topOf(tester, find.text('Moreau'));
      expect(title, lessThan(last));
      expect(last, lessThan(line));
      expect(line, lessThan(rest));
    });

    testWidgets('is not repeated below', (tester) async {
      await pumpView(
        tester,
        ballot(lastChoice: const CandidateChoice('basile')),
      );

      expect(find.text('Renard'), findsOneWidget);
    });

    testWidgets('its title is a heading', (tester) async {
      await pumpView(
        tester,
        ballot(lastChoice: const CandidateChoice('basile')),
      );

      expect(
        tester.getSemantics(find.text('Votre dernier vote')),
        isSemantics(isHeader: true),
      );
    });

    testWidgets('is not picked in advance, and a tap picks it', (
      tester,
    ) async {
      await pumpView(
        tester,
        ballot(lastChoice: const CandidateChoice('basile')),
      );

      expect(
        tester.getSemantics(
          find.bySemanticsLabel(RegExp('Basile Renard')).first,
        ),
        isSemantics(isSelected: false, isButton: true),
      );
      await tester.tap(find.text('Renard'));

      verify(() => bloc.add(const VoteCandidatePicked('basile'))).called(1);
    });

    testWidgets('picked, it is highlighted like any card', (tester) async {
      await pumpView(
        tester,
        ballot(lastChoice: const CandidateChoice('basile'), pickedId: 'basile'),
      );

      expect(
        tester.getSemantics(
          find.bySemanticsLabel(RegExp('Basile Renard')).first,
        ),
        isSemantics(isSelected: true, isButton: true),
      );
    });

    testWidgets('a blank vote comes first, and leaves the bottom', (
      tester,
    ) async {
      await pumpView(tester, ballot(lastChoice: const BlankChoice()));

      expect(find.text('Vote blanc'), findsOneWidget);
      expect(
        topOf(tester, find.text('Vote blanc')),
        lessThan(topOf(tester, find.text('Moreau'))),
      );
      expect(find.text('Votre dernier vote'), findsOneWidget);
    });

    testWidgets('without one, the list has no title and no line', (
      tester,
    ) async {
      await pumpView(tester, ballot());

      expect(find.text('Votre dernier vote'), findsNothing);
      expect(find.byType(DashedLine), findsNothing);
    });
  });

  group('the first round', () {
    testWidgets('lists the candidates in one column', (tester) async {
      await pumpView(tester, ballot());

      expect(find.text('1er tour'), findsOneWidget);
      expect(find.text('Fin dans'), findsOneWidget);
      expect(find.textContaining('Clôture'), findsNothing);
      expect(find.textContaining('hasard'), findsNothing);
      expect(find.text('Moreau'), findsOneWidget);
      expect(find.text('Parti alix'), findsOneWidget);
      expect(find.text('Renard'), findsOneWidget);
    });

    testWidgets('a tap picks a card', (tester) async {
      await pumpView(tester, ballot());

      await tester.tap(find.text('Moreau'));

      verify(() => bloc.add(const VoteCandidatePicked('alix'))).called(1);
    });

    testWidgets('the picked card is announced as selected', (tester) async {
      await pumpView(tester, ballot(pickedId: 'alix'));

      final selected = find.bySemanticsLabel(RegExp('Alix Moreau'));
      expect(
        tester.getSemantics(selected.first),
        isSemantics(isSelected: true, isButton: true),
      );
      final other = find.bySemanticsLabel(RegExp('Basile Renard'));
      expect(
        tester.getSemantics(other.first),
        isSemantics(isSelected: false, isButton: true),
      );
    });

    testWidgets('ends with the blank vote', (tester) async {
      await pumpView(tester, ballot());

      await tester.scrollUntilVisible(find.text('Vote blanc'), 200);
      expect(find.text('Vote blanc'), findsOneWidget);
      expect(find.textContaining('Compté parmi'), findsNothing);
    });

    testWidgets('the blank vote reads like the names', (tester) async {
      await pumpView(tester, ballot());

      await tester.scrollUntilVisible(find.text('Vote blanc'), 200);
      final blank = tester.widget<Text>(find.text('Vote blanc'));
      expect(blank.style, candidateNameStyle(baroBlue));
    });

    testWidgets('a tap on the blank vote picks it', (tester) async {
      await pumpView(tester, ballot());

      await tester.scrollUntilVisible(find.text('Vote blanc'), 200);
      await tester.tap(find.text('Vote blanc'));

      verify(() => bloc.add(const VoteBlankPicked())).called(1);
    });

    testWidgets('a picked blank vote can be sent', (tester) async {
      await pumpView(tester, ballot(blankPicked: true));

      await tester.tap(find.text('Voter'));

      verify(() => bloc.add(const VoteSubmitted())).called(1);
    });

    testWidgets('a tap on the picked card lets it go', (tester) async {
      await pumpView(tester, ballot(pickedId: 'alix'));

      await tester.tap(find.text('Moreau'));

      verify(() => bloc.add(const VoteCandidatePicked('alix'))).called(1);
    });

    testWidgets('the card link opens the programme in the browser', (
      tester,
    ) async {
      final launcher = FakeLinkLauncher();
      UrlLauncherPlatform.instance = launcher;
      await pumpView(tester, ballot());

      await tester.tap(find.bySemanticsLabel('Programme de Alix Moreau'));
      await tester.pump();

      expect(launcher.opened, 'https://example.org/alix');
      expect(launcher.mode, PreferredLaunchMode.externalApplication);
      expect(find.textContaining('page /'), findsNothing);
    });

    testWidgets('validating needs a choice', (tester) async {
      await pumpView(tester, ballot());

      await tester.tap(find.text('Voter'));

      verifyNever(() => bloc.add(const VoteSubmitted()));
    });

    testWidgets('validating sends the vote', (tester) async {
      await pumpView(tester, ballot(pickedId: 'alix'));

      await tester.tap(find.text('Voter'));

      verify(() => bloc.add(const VoteSubmitted())).called(1);
    });

    testWidgets('the button is red, the colour of the open vote', (
      tester,
    ) async {
      await pumpView(tester, ballot(pickedId: 'alix'));

      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Voter'),
      );
      expect(button.style?.backgroundColor?.resolve({}), baroRed);
    });

    testWidgets('the button keeps clear of the bottom edge only', (
      tester,
    ) async {
      await pumpView(tester, ballot(pickedId: 'alix'));

      final area = tester.widget<SafeArea>(
        find
            .ancestor(of: find.text('Voter'), matching: find.byType(SafeArea))
            .first,
      );
      expect(area.top, isFalse);
      expect(area.bottom, isTrue);
    });

    testWidgets('nothing can be sent twice', (tester) async {
      await pumpView(tester, ballot(pickedId: 'alix', submitting: true));

      await tester.tap(find.text('Voter'));

      verifyNever(() => bloc.add(const VoteSubmitted()));
    });

    testWidgets('the renewal can be switched on', (tester) async {
      await pumpView(tester, ballot());

      await tester.tap(find.byType(Switch));

      verify(() => bloc.add(const VoteRenewalChanged(renew: true))).called(1);
    });

    testWidgets('its name turns the renewal off too', (tester) async {
      await pumpView(tester, ballot(renew: true));

      await tester.tap(find.text('Reconduire pendant 7 jours'));

      verify(() => bloc.add(const VoteRenewalChanged(renew: false))).called(1);
    });

    testWidgets('in the duel, a running renewal is kept and extended', (
      tester,
    ) async {
      await pumpView(
        tester,
        ballot(round: 2, pickedId: 'alix', renew: true, renewalRunning: true),
      );

      expect(find.text('Garder ma reconduction'), findsOneWidget);
      expect(find.text('reconduction prolongée de 7 jours'), findsOneWidget);
      expect(find.text('vote reconduit sur 7 jours'), findsNothing);
    });

    testWidgets('the blue screen says an extended renewal', (tester) async {
      await pumpView(
        tester,
        const VoteDone(
          closesAt: '20:00',
          renewing: true,
          extendsRenewal: true,
          offersReminders: false,
        ),
      );

      expect(
        tester.widget<VotedView>(find.byType(VotedView)).extendsRenewal,
        isTrue,
      );
    });

    testWidgets('the button says when the vote is renewed', (tester) async {
      await pumpView(tester, ballot(pickedId: 'alix', renew: true));
      expect(find.text('vote reconduit sur 7 jours'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await pumpView(tester, ballot(pickedId: 'alix'));
      expect(find.text('vote reconduit sur 7 jours'), findsNothing);
      expect(find.text('Voter'), findsOneWidget);
    });

    testWidgets('a screen reader hears what the switch does, once', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpView(tester, ballot(renew: true));

      expect(
        tester.getSemantics(find.byType(Switch)),
        isSemantics(
          label: 'Reconduire pendant 7 jours',
          hasToggledState: true,
          isToggled: true,
        ),
      );
      expect(
        find.bySemanticsLabel('Reconduire pendant 7 jours'),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('the "i" explains the renewal', (tester) async {
      await pumpView(tester, ballot(renew: true));

      await tester.tap(find.byTooltip('Comment marche la reconduction'));
      await tester.pumpAndSettle();
      expect(find.text('Vote reconduit'), findsOneWidget);
      expect(find.textContaining('changer de vote chaque jour'), findsOne);

      await tester.tap(find.text("J'ai compris"));
      await tester.pumpAndSettle();
      expect(find.text('Vote reconduit'), findsNothing);
    });

    testWidgets('the renewal is frozen while the vote is sent', (tester) async {
      await pumpView(tester, ballot(pickedId: 'alix', submitting: true));

      await tester.tap(find.byType(Switch));
      await tester.tap(find.text('Reconduire pendant 7 jours'));

      verifyNever(() => bloc.add(const VoteRenewalChanged(renew: true)));
    });

    testWidgets('a failure asks to try again', (tester) async {
      await pumpView(tester, ballot(pickedId: 'alix', problem: true));

      expect(find.textContaining('Réessayez'), findsOneWidget);
    });

    testWidgets('no deadline, no countdown', (tester) async {
      await pumpView(tester, ballot(withDeadline: false));

      expect(find.textContaining(':00:'), findsNothing);
    });
  });

  group('the duel', () {
    void usePhone(WidgetTester tester) {
      tester.view.physicalSize = const Size(1170, 2532);
      addTearDown(tester.view.resetPhysicalSize);
    }

    testWidgets('gives two cards of the same size', (tester) async {
      usePhone(tester);
      await pumpView(tester, ballot(round: 2, pickedId: 'alix'));

      expect(find.text('2nd tour'), findsOneWidget);
      final first = tester.getSize(find.text('Moreau').hitTestable());
      expect(first.height, greaterThan(0));
      final cards = find
          .descendant(
            of: find.byType(BallotCard),
            matching: find.byType(Material),
          )
          .evaluate()
          .where((element) {
            return (element.widget as Material).shape is RoundedRectangleBorder;
          })
          .toList();
      expect(cards, hasLength(2));
      expect(cards.first.size, cards.last.size);
    });

    testWidgets('offers a blank vote under the duel', (tester) async {
      usePhone(tester);
      await pumpView(tester, ballot(round: 2));

      final duel = tester.getBottomLeft(find.text('Moreau'));
      final blank = tester.getTopLeft(find.text('Vote blanc'));
      expect(blank.dy, greaterThan(duel.dy));
    });

    testWidgets('the blank vote under the duel reads like the names', (
      tester,
    ) async {
      usePhone(tester);
      await pumpView(tester, ballot(round: 2));

      final name = tester.widget<Text>(find.text('Moreau')).style;
      final blank = tester.widget<Text>(find.text('Vote blanc')).style;
      expect(blank, candidateNameStyle(baroBlue));
      expect(name?.fontFamily, blank?.fontFamily);
      expect(name?.fontSize, blank?.fontSize);
      expect(name?.fontWeight, blank?.fontWeight);
    });

    testWidgets('a name takes two lines: first name, then family name', (
      tester,
    ) async {
      usePhone(tester);
      await pumpView(tester, ballot(round: 2));

      final first = tester.getCenter(find.text('Alix'));
      final family = tester.getCenter(find.text('Moreau'));
      expect(first.dy, lessThan(family.dy));
      expect(find.bySemanticsLabel(RegExp('Alix Moreau')), findsWidgets);
    });

    testWidgets('sets the two candidates face to face', (tester) async {
      usePhone(tester);
      await pumpView(tester, ballot(round: 2));

      final left = tester.getCenter(find.text('Moreau'));
      final right = tester.getCenter(find.text('Renard'));
      expect(left.dx, lessThan(right.dx));
      expect(left.dy, right.dy);
      expect(find.text('VS'), findsOneWidget);
    });

    testWidgets('never shows a score while the vote is open', (tester) async {
      usePhone(tester);
      await pumpView(tester, ballot(round: 2));

      expect(find.textContaining('%'), findsNothing);
    });

    testWidgets('a tap picks a card', (tester) async {
      usePhone(tester);
      await pumpView(tester, ballot(round: 2));

      await tester.tap(find.text('Renard'));

      verify(() => bloc.add(const VoteCandidatePicked('basile'))).called(1);
    });
  });

  group('without a session', () {
    Future<void> reachSignIn(WidgetTester tester, Object? popResult) async {
      whenListen(
        bloc,
        Stream<VoteState>.value(
          ballot(pickedId: 'alix').copyWith(signInNeeded: true),
        ),
        initialState: ballot(pickedId: 'alix'),
      );
      await tester.pumpWidget(
        routed(
          popResult: popResult,
          BlocProvider<VoteBloc>.value(value: bloc, child: const VoteView()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('page /connexion'), findsOneWidget);
      await tester.tap(find.text('Fermer'));
      await tester.pumpAndSettle();
    }

    testWidgets('a sign-in resumes the vote', (tester) async {
      await reachSignIn(tester, true);

      verify(
        () => bloc.add(const VoteSignInFinished(signedIn: true)),
      ).called(1);
    });

    testWidgets('opens the sign-in once for one vote', (tester) async {
      final asked = ballot(pickedId: 'alix').copyWith(signInNeeded: true);
      whenListen(
        bloc,
        Stream<VoteState>.fromIterable([
          asked,
          asked.copyWith(pickedId: 'basile'),
        ]),
        initialState: ballot(pickedId: 'alix'),
      );
      await tester.pumpWidget(
        routed(
          BlocProvider<VoteBloc>.value(value: bloc, child: const VoteView()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Fermer'));
      await tester.pumpAndSettle();

      expect(find.text('page /connexion'), findsNothing);
    });

    testWidgets('closing the sign-in keeps the ballot', (tester) async {
      await reachSignIn(tester, null);

      verify(
        () => bloc.add(const VoteSignInFinished(signedIn: false)),
      ).called(1);
    });
  });
}
