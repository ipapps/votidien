import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/ui/core/portrait.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/features/vote/bloc/vote_bloc.dart';
import 'package:votidien/ui/features/vote/views/ballot.dart';
import 'package:votidien/ui/features/vote/views/blank_card.dart';

import '../../../../helpers/fake_link_launcher.dart';
import '../../../../helpers/fixtures.dart';

class MockVoteBloc extends MockBloc<VoteEvent, VoteState> implements VoteBloc {}

void main() {
  late MockVoteBloc bloc;

  Future<void> pump(WidgetTester tester, Widget child) async {
    // A phone, as the ballot is drawn for one.
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      themed(
        BlocProvider<VoteBloc>.value(
          value: bloc,
          child: Scaffold(body: child),
        ),
      ),
    );
  }

  /// The card itself, not the Material of the page or of the link.
  Material cardOf(WidgetTester tester, Candidate candidate) {
    return tester.widget<Material>(
      find
          .descendant(
            of: find.byWidgetPredicate(
              (widget) => widget is BallotCard && widget.candidate == candidate,
            ),
            matching: find.byType(Material),
          )
          .first,
    );
  }

  ButtonStyle? linkStyle(WidgetTester tester) {
    return tester.widget<TextButton>(find.byType(TextButton)).style;
  }

  setUp(() => bloc = MockVoteBloc());

  group('a card of the list', () {
    Future<void> pumpCard(
      WidgetTester tester, {
      required bool selected,
    }) {
      return pump(
        tester,
        Center(
          child: BallotCard(
            candidate: alix,
            selected: selected,
            child: const SizedBox(
              height: 120,
              width: 300,
              child: Text('Carte'),
            ),
          ),
        ),
      );
    }

    testWidgets('free, it is white with a thin line', (tester) async {
      await pumpCard(tester, selected: false);

      final card = cardOf(tester, alix);
      expect(card.color, baroWhite);
      final shape = card.shape! as RoundedRectangleBorder;
      expect(shape.side.color, baroLine);
    });

    testWidgets('picked, it turns blue', (tester) async {
      await pumpCard(tester, selected: true);

      final card = cardOf(tester, alix);
      expect(card.color, baroBlue);
      final shape = card.shape! as RoundedRectangleBorder;
      expect(shape.side.color, baroBlue);
    });

    testWidgets('free, its link is blue, without a plate', (tester) async {
      await pumpCard(tester, selected: false);

      expect(linkStyle(tester)?.foregroundColor?.resolve({}), baroBlue);
      expect(linkStyle(tester)?.backgroundColor?.resolve({}), isNull);
    });

    testWidgets('picked, its link turns white, without a plate', (
      tester,
    ) async {
      await pumpCard(tester, selected: true);

      expect(linkStyle(tester)?.foregroundColor?.resolve({}), baroWhite);
      expect(linkStyle(tester)?.backgroundColor?.resolve({}), isNull);
    });

    testWidgets('the link shares the line of the logo, at the bottom', (
      tester,
    ) async {
      await pumpCard(tester, selected: false);

      final card = tester.getRect(find.byType(BallotCard));
      final link = tester.getRect(find.byType(TextButton));
      expect(card.bottom - link.bottom, lessThan(card.height / 2));
      expect(link.top - card.top, greaterThan(card.height / 2));
    });

    testWidgets('a tap picks the candidate', (tester) async {
      await pumpCard(tester, selected: false);

      await tester.tap(find.text('Carte'));

      verify(() => bloc.add(const VoteCandidatePicked('alix'))).called(1);
    });

    testWidgets('a screen reader hears a button, picked or not', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpCard(tester, selected: false);
      expect(
        tester.getSemantics(find.text('Carte')),
        isSemantics(label: 'Carte', isButton: true, isSelected: false),
      );

      await pumpCard(tester, selected: true);
      expect(
        tester.getSemantics(find.text('Carte')),
        isSemantics(label: 'Carte', isButton: true, isSelected: true),
      );
      handle.dispose();
    });

    testWidgets('the link is a button named for the candidate', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpCard(tester, selected: false);

      expect(
        tester.getSemantics(find.bySemanticsLabel('Programme de Alix Moreau')),
        isSemantics(label: 'Programme de Alix Moreau', isButton: true),
      );
      expect(find.bySemanticsLabel('Programme'), findsNothing);
      handle.dispose();
    });

    testWidgets('the link opens the programme in the browser', (
      tester,
    ) async {
      final launcher = FakeLinkLauncher();
      UrlLauncherPlatform.instance = launcher;
      await pumpCard(tester, selected: false);

      await tester.tap(find.text('Programme'));
      await tester.pump();

      expect(launcher.opened, 'https://example.org/alix');
      verifyNever(() => bloc.add(const VoteCandidatePicked('alix')));
    });
  });

  group('a card over a photo', () {
    Future<void> pumpCard(
      WidgetTester tester, {
      required bool selected,
    }) {
      return pump(
        tester,
        Center(
          child: BallotCard(
            candidate: alix,
            selected: selected,
            overPhoto: true,
            child: const SizedBox(
              height: 120,
              width: 300,
              child: Text('Carte'),
            ),
          ),
        ),
      );
    }

    testWidgets('free, its link stays blue on a white plate', (tester) async {
      await pumpCard(tester, selected: false);

      expect(linkStyle(tester)?.foregroundColor?.resolve({}), baroBlue);
      expect(linkStyle(tester)?.backgroundColor?.resolve({}), baroWhite);
    });

    testWidgets('picked, its link stays blue on a white plate', (
      tester,
    ) async {
      await pumpCard(tester, selected: true);

      expect(linkStyle(tester)?.foregroundColor?.resolve({}), baroBlue);
      expect(linkStyle(tester)?.backgroundColor?.resolve({}), baroWhite);
    });

    testWidgets('the link sits at the top', (tester) async {
      await pumpCard(tester, selected: false);

      final card = tester.getRect(find.byType(BallotCard));
      final link = tester.getRect(find.byType(TextButton));
      expect(link.top - card.top, lessThan(card.height / 2));
    });
  });

  group('the duel', () {
    VoteBallot duel({String? pickedId, bool blankPicked = false}) {
      return VoteBallot(
        day: '2027-01-12',
        round: 2,
        closesAt: '20:00',
        deadline: null,
        candidates: [alix, basile],
        pickedId: pickedId,
        blankPicked: blankPicked,
      );
    }

    testWidgets('sets two cards face to face, each with its photo', (
      tester,
    ) async {
      await pump(tester, DuelCards(ballot: duel()));

      final cards = tester.widgetList<BallotCard>(find.byType(BallotCard));
      expect(cards.map((card) => card.candidate), [alix, basile]);
      expect(cards.map((card) => card.overPhoto), [true, true]);
      expect(find.byType(PortraitPanel), findsNWidgets(2));
      final left = tester.getCenter(find.text('Moreau'));
      final right = tester.getCenter(find.text('Renard'));
      expect(left.dx, lessThan(right.dx));
      expect(find.text('Parti alix'), findsOneWidget);
      expect(find.text('Parti basile'), findsOneWidget);
    });

    testWidgets('the links of the duel sit on a white plate', (tester) async {
      await pump(tester, DuelCards(ballot: duel()));

      for (final link in tester.widgetList<TextButton>(
        find.byType(TextButton),
      )) {
        expect(link.style?.backgroundColor?.resolve({}), baroWhite);
      }
    });

    testWidgets('nothing picked, both cards are free', (tester) async {
      await pump(tester, DuelCards(ballot: duel()));

      expect(cardOf(tester, alix).color, baroWhite);
      expect(cardOf(tester, basile).color, baroWhite);
      expect(
        tester.widget<Text>(find.text('Parti alix')).style?.color,
        baroMuted,
      );
    });

    testWidgets('the picked card alone turns blue', (tester) async {
      await pump(tester, DuelCards(ballot: duel(pickedId: 'basile')));

      expect(cardOf(tester, alix).color, baroWhite);
      expect(cardOf(tester, basile).color, baroBlue);
      expect(
        tester.widget<Text>(find.text('Parti basile')).style?.color,
        baroWhite,
      );
      expect(
        tester.widget<Text>(find.text('Parti alix')).style?.color,
        baroMuted,
      );
    });

    testWidgets('offers the blank vote under the duel', (tester) async {
      await pump(tester, DuelCards(ballot: duel()));

      final blank = find.byType(BlankCard);
      expect(tester.widget<BlankCard>(blank).selected, isFalse);
      expect(
        tester.getTopLeft(blank).dy,
        greaterThan(tester.getBottomLeft(find.text('Moreau')).dy),
      );
    });

    testWidgets('a picked blank vote shows', (tester) async {
      await pump(tester, DuelCards(ballot: duel(blankPicked: true)));

      final blank = tester.widget<BlankCard>(find.byType(BlankCard));
      expect(blank.selected, isTrue);
      expect(cardOf(tester, alix).color, baroWhite);
    });

    testWidgets('a tap on a card picks its candidate', (tester) async {
      await pump(tester, DuelCards(ballot: duel()));

      await tester.tap(find.text('Renard'));

      verify(() => bloc.add(const VoteCandidatePicked('basile'))).called(1);
    });

    testWidgets('« VS » stands between them, silent to a screen reader', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pump(tester, DuelCards(ballot: duel()));

      expect(find.text('VS'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('VS')), findsNothing);
      handle.dispose();
    });
  });
}
