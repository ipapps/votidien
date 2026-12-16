import 'dart:io';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/domain/models/today.dart';
import 'package:votidien/ui/features/about/bloc/about_bloc.dart';
import 'package:votidien/ui/features/about/views/about_page.dart';
import 'package:votidien/ui/features/home/bloc/home_bloc.dart';
import 'package:votidien/ui/features/home/views/home_page.dart';
import 'package:votidien/ui/features/vote/bloc/vote_bloc.dart';
import 'package:votidien/ui/features/vote/views/vote_page.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/routed.dart';

class MockHomeBloc extends MockBloc<HomeEvent, HomeState> implements HomeBloc {}

class MockVoteBloc extends MockBloc<VoteEvent, VoteState> implements VoteBloc {}

class MockAboutBloc extends MockBloc<AboutEvent, AboutState>
    implements AboutBloc {}

Future<void> _loadFont(String family, String file) async {
  final bytes = File('assets/fonts/$file').readAsBytesSync();
  final loader = FontLoader(family)
    ..addFont(Future.value(ByteData.sublistView(bytes)));
  await loader.load();
}

/// The texts of the screen that need more height than they got, or more lines
/// than they may take: a fixed height cuts a text without any error.
List<String> _cutTexts(WidgetTester tester) {
  return [
    for (final element in find.byType(RichText).evaluate())
      if (element.renderObject case final RenderParagraph paragraph
          when paragraph.didExceedMaxLines ||
              paragraph.getMaxIntrinsicHeight(paragraph.size.width) >
                  paragraph.size.height + 0.5)
        paragraph.text.toPlainText(),
  ];
}

/// A screen, and the text size its owner asked for.
typedef Screen = ({String name, Size size, double textScale});

const _screens = <Screen>[
  (
    name: 'the smallest iPhone, text ×1.5',
    size: Size(320, 568),
    textScale: 1.5,
  ),
  (name: 'an iPhone SE, text ×2', size: Size(375, 667), textScale: 2),
  (name: 'a 13-inch iPad, upright', size: Size(1032, 1376), textScale: 1),
  (name: 'a 13-inch iPad, sideways', size: Size(1376, 1032), textScale: 1),
  (name: 'an Android tablet, sideways', size: Size(1280, 800), textScale: 1),
];

/// Real long names, on small phones with the text enlarged, and on tablets: a
/// screen that overflows fails its test here. The real fonts matter, since
/// Anton is far narrower than the square font of the tests.
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _loadFont('Anton', 'Anton-Regular.ttf');
    await _loadFont('Archivo', 'Archivo.ttf');
  });

  final long = candidate(
    'alix',
    name: 'Jean-Baptiste de La Rochefoucauld',
    sex: Sex.female,
  );
  final other = candidate('basile', name: 'Marie-Antoinette Beauregard');
  final third = candidate('camille', name: 'Pierre-Emmanuel Saint-Exupéry');
  final everyone = {long.id: long, other.id: other, third.id: third};

  for (final phone in _screens) {
    group(phone.name, () {
      Future<void> pumpScreen(WidgetTester tester, Widget screen) async {
        tester.view
          ..physicalSize = phone.size
          ..devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = phone.textScale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(routed(screen));
        await tester.pump();
      }

      Future<void> pumpHome(WidgetTester tester, HomeState state) {
        final bloc = MockHomeBloc();
        when(() => bloc.state).thenReturn(state);
        return pumpScreen(
          tester,
          BlocProvider<HomeBloc>.value(value: bloc, child: const HomeView()),
        );
      }

      Future<void> pumpVote(WidgetTester tester, VoteState state) {
        final bloc = MockVoteBloc();
        when(() => bloc.state).thenReturn(state);
        return pumpScreen(
          tester,
          BlocProvider<VoteBloc>.value(value: bloc, child: const VoteView()),
        );
      }

      VoteBallot ballot(int round, List<Candidate> candidates) {
        return VoteBallot(
          day: '2027-01-12',
          round: round,
          closesAt: '18:00',
          deadline: DateTime.now().add(const Duration(hours: 3)),
          candidates: candidates,
          pickedId: long.id,
          renew: true,
        );
      }

      testWidgets('the home screen holds in the morning', (tester) async {
        await pumpHome(
          tester,
          HomeLoaded(
            today: today(open: openRound()),
            deadline: DateTime.now().add(const Duration(hours: 3)),
            live: const Live(round: 1, voters: 1234567),
            latest: closedDay,
            history: const [closedDay],
            candidates: everyone,
            myDay: null,
          ),
        );

        expect(tester.takeException(), isNull);
        expect(_cutTexts(tester), isEmpty);
      });

      testWidgets('the home screen holds during the duel', (tester) async {
        await pumpHome(
          tester,
          HomeLoaded(
            today: today(
              open: openRound(round: 2),
              duel: const Duel(first: 'alix', second: 'basile'),
            ),
            deadline: DateTime.now().add(const Duration(minutes: 40)),
            live: const Live(round: 2, voters: 98765),
            latest: const DayResult(
              day: '2027-01-12',
              winnerId: null,
              rounds: [firstRound],
            ),
            history: const [closedDay],
            candidates: everyone,
            myDay: const MyDay(
              votedRound1: true,
              votedRound2: false,
              renewing: true,
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(_cutTexts(tester), isEmpty);
      });

      testWidgets('the evening results hold', (tester) async {
        await pumpHome(
          tester,
          HomeLoaded(
            today: today(),
            deadline: null,
            live: null,
            latest: closedDay,
            history: const [closedDay],
            candidates: everyone,
            myDay: null,
          ),
        );
        await tester.tap(find.text('2nd tour'));
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(_cutTexts(tester), isEmpty);
      });

      testWidgets('the first round holds', (tester) async {
        await pumpVote(tester, ballot(1, [long, other, alix]));

        expect(tester.takeException(), isNull);
        expect(_cutTexts(tester), isEmpty);
      });

      testWidgets('the duel holds', (tester) async {
        await pumpVote(tester, ballot(2, [long, other]));

        expect(tester.takeException(), isNull);
        expect(_cutTexts(tester), isEmpty);
      });

      testWidgets('the blue screen of the vote holds', (tester) async {
        await pumpVote(
          tester,
          VoteDone(
            closesAt: '18:00',
            renewing: true,
            offersReminders: true,
            ballotName: long.name,
          ),
        );

        expect(tester.takeException(), isNull);
        expect(_cutTexts(tester), isEmpty);
      });

      testWidgets('À propos holds', (tester) async {
        final bloc = MockAboutBloc();
        when(() => bloc.state).thenReturn(
          const AboutLoaded(
            signedIn: true,
            renewing: true,
            reminders: true,
            hours: hours,
          ),
        );
        await pumpScreen(
          tester,
          BlocProvider<AboutBloc>.value(value: bloc, child: const AboutView()),
        );

        expect(tester.takeException(), isNull);
        expect(_cutTexts(tester), isEmpty);
      });
    });
  }
}
