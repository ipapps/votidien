import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:votidien/domain/models/today.dart';
import 'package:votidien/ui/core/baro_button.dart';
import 'package:votidien/ui/core/ceremony_parts.dart';
import 'package:votidien/ui/core/countdown.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/pills.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/core/vote_action.dart';
import 'package:votidien/ui/core/web_closed_view.dart';
import 'package:votidien/ui/features/site/bloc/site_bloc.dart';
import 'package:votidien/ui/features/site/views/site_panel.dart';

import '../../../../helpers/fake_link_launcher.dart';
import '../../../../helpers/fixtures.dart';
import '../../../../helpers/routed.dart';

class MockSiteBloc extends MockBloc<SiteEvent, SiteState> implements SiteBloc {}

void main() {
  late MockSiteBloc bloc;
  final deadline = DateTime.now().add(const Duration(hours: 1));

  SiteLoaded loaded(
    Today day, {
    int? voters = 12345,
    DateTime? closes,
    SiteVoting voting = SiteVoting.none,
    MyDay? myDay,
  }) {
    return SiteLoaded(
      today: day,
      deadline: closes,
      live: voters == null ? null : Live(round: 1, voters: voters),
      latest: null,
      candidates: candidatesById,
      history: const [],
      voting: voting,
      myDay: myDay,
    );
  }

  Future<void> pumpPanel(WidgetTester tester, SiteLoaded state) async {
    await tester.pumpWidget(
      routed(
        BlocProvider<SiteBloc>.value(
          value: bloc,
          child: Scaffold(
            body: ColoredBox(
              color: baroBlue,
              child: SitePanel(state: state),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  StatusPill pill(WidgetTester tester) {
    return tester.widget<StatusPill>(find.byType(StatusPill));
  }

  setUp(() => bloc = MockSiteBloc());

  testWidgets('names the site', (tester) async {
    await pumpPanel(tester, loaded(today()));

    expect(find.text('Votidien'), findsOneWidget);
    expect(
      find.text('Le baromètre quotidien de la présidentielle'),
      findsOneWidget,
    );
  });

  group('a closed vote', () {
    testWidgets('says when the vote opens', (tester) async {
      await pumpPanel(tester, loaded(today()));

      expect(pill(tester).label, 'Vote fermé');
      expect(pill(tester).live, isFalse);
      expect(find.text('Ouverture à 08:00.'), findsOneWidget);
      expect(find.byType(VoteAction), findsNothing);
    });

    testWidgets('sends to tomorrow once the day is over', (tester) async {
      final day = today(
        lastClosure: const Closure(day: '2027-01-12', round: 2),
      );
      await pumpPanel(tester, loaded(day));

      expect(pill(tester).label, 'Vote fermé');
      expect(find.text('Prochain vote demain à 08:00.'), findsOneWidget);
    });

    testWidgets('after the first round only, it opens again today', (
      tester,
    ) async {
      final day = today(
        lastClosure: const Closure(day: '2027-01-12', round: 1),
      );
      await pumpPanel(tester, loaded(day));

      expect(find.text('Ouverture à 08:00.'), findsOneWidget);
    });

    testWidgets("after yesterday's evening, it opens today", (tester) async {
      final day = today(
        lastClosure: const Closure(day: '2027-01-11', round: 2),
      );
      await pumpPanel(tester, loaded(day));

      expect(find.text('Ouverture à 08:00.'), findsOneWidget);
    });

    testWidgets('says when the vote is paused', (tester) async {
      await pumpPanel(tester, loaded(today(status: AppStatus.paused)));

      expect(pill(tester).label, 'Vote suspendu');
      expect(find.text('Le vote reprendra dès que possible.'), findsOneWidget);
    });

    testWidgets('says when the barometer is over', (tester) async {
      await pumpPanel(tester, loaded(today(status: AppStatus.finished)));

      expect(pill(tester).label, 'Baromètre terminé');
      expect(
        find.text("L'élection est passée. Merci d'avoir voté."),
        findsOneWidget,
      );
    });

    testWidgets('says why the vote is cut during the silence', (
      tester,
    ) async {
      await pumpPanel(tester, loaded(today(status: AppStatus.silence)));

      expect(pill(tester).label, 'Silence');
      expect(
        find.text(
          "Autour de chaque tour de l'élection, le vote est coupé et les "
          'résultats ne sont pas affichés.',
        ),
        findsOneWidget,
      );
    });
  });

  group('an open round', () {
    testWidgets('shows the round live, its voters and the time left', (
      tester,
    ) async {
      await pumpPanel(
        tester,
        loaded(today(open: openRound()), closes: deadline),
      );

      expect(pill(tester).label, '1er tour en cours');
      expect(pill(tester).live, isTrue);
      expect(find.byType(LiveDot), findsOneWidget);
      expect(find.text(thousandsText(12345)), findsOneWidget);
      expect(find.text('votants'), findsOneWidget);
      final left = tester.widget<TimeLeft>(find.byType(TimeLeft));
      expect(left.deadline, deadline);
      expect(find.text('Fin dans'), findsOneWidget);
    });

    testWidgets('the live view offers no way to vote', (tester) async {
      await pumpPanel(
        tester,
        loaded(today(open: openRound()), closes: deadline),
      );

      expect(find.byType(VoteAction), findsNothing);
      expect(find.byType(BaroButton), findsNothing);
      expect(find.text(webClosedText), findsNothing);
    });

    testWidgets('names the second round', (tester) async {
      await pumpPanel(tester, loaded(today(open: openRound(round: 2))));

      expect(pill(tester).label, '2nd tour en cours');
    });

    testWidgets('counts one voter in the singular', (tester) async {
      await pumpPanel(tester, loaded(today(open: openRound()), voters: 1));

      expect(find.text('1'), findsOneWidget);
      expect(find.text('votant'), findsOneWidget);
      expect(find.text('votants'), findsNothing);
    });

    testWidgets('counts two voters in the plural', (tester) async {
      await pumpPanel(tester, loaded(today(open: openRound()), voters: 2));

      expect(find.text('votants'), findsOneWidget);
    });

    testWidgets('without a count yet, reads zero voter', (tester) async {
      await pumpPanel(tester, loaded(today(open: openRound()), voters: null));

      expect(find.text('0'), findsOneWidget);
      expect(find.text('votant'), findsOneWidget);
    });

    testWidgets('shows no time left without a deadline', (tester) async {
      await pumpPanel(tester, loaded(today(open: openRound())));

      expect(find.byType(TimeLeft), findsNothing);
      expect(find.text('Fin dans'), findsNothing);
    });
  });

  group('on the voting page', () {
    testWidgets('a visitor who has not voted opens the ballot', (
      tester,
    ) async {
      await pumpPanel(
        tester,
        loaded(today(open: openRound()), voting: SiteVoting.open),
      );

      final action = tester.widget<VoteAction>(find.byType(VoteAction));
      expect(action.open, openRound());
      expect(action.myDay, isNull);
      expect(find.text(webClosedText), findsNothing);

      await tester.tap(find.text('Voter au 1er tour'));
      await tester.pumpAndSettle();

      verify(() => bloc.add(const SiteBallotOpened())).called(1);
      expect(find.text('page /vote'), findsOneWidget);
    });

    testWidgets('a voter sees their stamp', (tester) async {
      const voted = MyDay(
        votedRound1: true,
        votedRound2: false,
        renewing: false,
      );
      await pumpPanel(
        tester,
        loaded(
          today(open: openRound()),
          voting: SiteVoting.open,
          myDay: voted,
        ),
      );

      expect(tester.widget<VoteAction>(find.byType(VoteAction)).myDay, voted);
      expect(find.byType(CeremonyStamp), findsOneWidget);
    });

    testWidgets('a closed website sends to the app, in white', (
      tester,
    ) async {
      final launcher = FakeLinkLauncher();
      UrlLauncherPlatform.instance = launcher;
      await pumpPanel(
        tester,
        loaded(today(open: openRound()), voting: SiteVoting.closed),
      );

      expect(find.text(webClosedText), findsOneWidget);
      expect(find.byType(VoteAction), findsNothing);
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.style?.backgroundColor?.resolve({}), baroWhite);
      expect(button.style?.foregroundColor?.resolve({}), baroBlue);

      await tester.tap(find.text("Voter dans l'application"));
      await tester.pump();

      expect(launcher.opened, endsWith('/app'));
    });
  });
}
