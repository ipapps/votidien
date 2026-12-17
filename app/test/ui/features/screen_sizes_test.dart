import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/domain/models/shifts.dart';
import 'package:votidien/domain/models/today.dart';
import 'package:votidien/domain/models/trends.dart';
import 'package:votidien/domain/use_cases/compute_candidate_record.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/race_row.dart';
import 'package:votidien/ui/features/about/bloc/about_bloc.dart';
import 'package:votidien/ui/features/about/views/about_page.dart';
import 'package:votidien/ui/features/candidates/bloc/candidate_bloc.dart';
import 'package:votidien/ui/features/candidates/views/candidate_page.dart';
import 'package:votidien/ui/features/home/bloc/home_bloc.dart';
import 'package:votidien/ui/features/home/views/home_page.dart';
import 'package:votidien/ui/features/trends/bloc/trends_bloc.dart';
import 'package:votidien/ui/features/trends/views/trends_page.dart';
import 'package:votidien/ui/features/vote/bloc/vote_bloc.dart';
import 'package:votidien/ui/features/vote/views/vote_page.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/fonts.dart';
import '../../helpers/routed.dart';

class MockHomeBloc extends MockBloc<HomeEvent, HomeState> implements HomeBloc {}

class MockVoteBloc extends MockBloc<VoteEvent, VoteState> implements VoteBloc {}

class MockAboutBloc extends MockBloc<AboutEvent, AboutState>
    implements AboutBloc {}

class MockCandidateBloc extends MockBloc<CandidateEvent, CandidateState>
    implements CandidateBloc {}

class MockTrendsBloc extends MockBloc<TrendsEvent, TrendsState>
    implements TrendsBloc {}

Iterable<RenderParagraph> _paragraphs(WidgetTester tester) sync* {
  for (final element in find.byType(RichText).evaluate()) {
    if (element.renderObject case final RenderParagraph paragraph) {
      yield paragraph;
    }
  }
}

/// The texts of the screen that need more height than they got, more lines
/// than they may take, or more width than their box for a single word: a
/// fixed size cuts a text without any error, and a narrow one breaks a word
/// in two.
List<String> _cutTexts(
  WidgetTester tester, {
  Set<RenderObject?> spared = const {},
}) {
  return [
    for (final paragraph in _paragraphs(tester))
      if (!spared.contains(paragraph) &&
          (paragraph.didExceedMaxLines ||
              paragraph.getMaxIntrinsicHeight(paragraph.size.width) >
                  paragraph.size.height + 0.5 ||
              paragraph.getMinIntrinsicWidth(double.infinity) >
                  paragraph.size.width + 0.5))
        paragraph.text.toPlainText(),
  ];
}

/// The texts drawn over one another: no error says so either.
List<String> _overlappingTexts(WidgetTester tester) {
  final boxes = [
    for (final paragraph in _paragraphs(tester))
      if (paragraph.text.toPlainText().trim().isNotEmpty)
        (
          text: paragraph.text.toPlainText(),
          box: MatrixUtils.transformRect(
            paragraph.getTransformTo(null),
            Offset.zero & paragraph.size,
          ).deflate(1),
        ),
  ];
  return [
    for (final (index, one) in boxes.indexed)
      for (final other in boxes.skip(index + 1))
        if (one.box.overlaps(other.box)) '${one.text} / ${other.text}',
  ];
}

/// Nothing overflows, and every text shows whole, on its own. The [overlays]
/// of the vote pass over its cards by design: the cards scroll under its
/// panel, and the ballot falls into the box. At the usual text size, a name
/// too long for the line of its bar ends in « … », as it always has: the
/// race spares its [cutNames].
void _expectHolds(
  WidgetTester tester, {
  bool overlays = false,
  bool cutNames = false,
}) {
  expect(tester.takeException(), isNull);
  final spared = {
    if (cutNames)
      for (final element
          in find
              .descendant(
                of: find.byType(RaceRow),
                matching: find.byType(RichText),
              )
              .evaluate())
        if (element.renderObject case final RenderParagraph paragraph
            when paragraph.overflow == TextOverflow.ellipsis)
          paragraph,
  };
  expect(_cutTexts(tester, spared: spared), isEmpty);
  if (!overlays) expect(_overlappingTexts(tester), isEmpty);
}

String _twoDigits(int number) => number.toString().padLeft(2, '0');

/// Fourteen evenings up to Monday 11 January, both rounds closed.
List<DayResult> _fortnight() {
  return [
    for (var index = 0; index < 14; index++)
      if (DateTime.utc(2026, 12, 29).add(Duration(days: index)) case final date)
        DayResult(
          day:
              '${date.year}-${_twoDigits(date.month)}-'
              '${_twoDigits(date.day)}',
          winnerId: 'alix',
          rounds: [
            RoundResult(
              round: 1,
              voters: 123456,
              blankVotes: 4321,
              ranking: [
                Place(
                  candidateId: 'alix',
                  votes: 45678,
                  shareTenths: 346 + index,
                ),
                const Place(
                  candidateId: 'basile',
                  votes: 34567,
                  shareTenths: 284,
                ),
                Place(
                  candidateId: 'camille',
                  votes: 23456,
                  shareTenths: 238 - index,
                ),
                const Place(
                  candidateId: 'dorian',
                  votes: 1234,
                  shareTenths: 11,
                ),
              ],
            ),
            const RoundResult(
              round: 2,
              voters: 98765,
              ranking: [
                Place(candidateId: 'alix', votes: 52345, shareTenths: 556),
                Place(candidateId: 'basile', votes: 41876, shareTenths: 444),
              ],
            ),
          ],
        ),
  ];
}

const _shifts = Shifts(
  day: '2027-01-11',
  daily: [
    VoterFlow(fromId: 'alix', toId: 'basile', voters: 1234, shareTenths: 167),
    VoterFlow(
      fromId: 'basile',
      toId: 'basile',
      voters: 56789,
      shareTenths: 868,
    ),
  ],
  transfers: [
    VoterFlow(fromId: 'camille', toId: 'alix', voters: 2345, shareTenths: 500),
  ],
  loyalty: [
    Loyalty(candidateId: 'alix', loyal: 3456, voters: 4567, shareTenths: 757),
  ],
);

const _trends = Trends(
  days: 14,
  evenings: 14,
  wins: [
    Tally(candidateId: 'alix', count: 10),
    Tally(candidateId: 'basile', count: 4),
  ],
  currentStreak: Streak(
    candidateId: 'basile',
    evenings: 2,
    lastDay: '2027-01-11',
  ),
  recordStreak: Streak(candidateId: 'alix', evenings: 5, lastDay: '2027-01-08'),
  duels: [
    Tally(candidateId: 'alix', count: 12),
    Tally(candidateId: 'basile', count: 9),
  ],
  week: WeekMoves(
    fromDay: '2027-01-04',
    fromVoters: 98765,
    toDay: '2027-01-11',
    toVoters: 123456,
    rise: ShareMove(candidateId: 'camille', fromTenths: 301, toTenths: 343),
    fall: ShareMove(candidateId: 'alix', fromTenths: 250, toTenths: 198),
  ),
  turnout: Turnout(
    latestDay: '2027-01-11',
    latestVoters: 123456,
    recordDay: '2027-01-09',
    recordVoters: 151234,
  ),
  turnover: Turnover(changed: 12345, voters: 100000, shareTenths: 123),
  gainer: Balance(candidateId: 'basile', arrived: 5234, left: 1876),
  loser: Balance(candidateId: 'alix', arrived: 312, left: 2456),
  shifts: _shifts,
);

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
  setUpAll(loadRealFonts);

  final long = candidate(
    'alix',
    name: 'Jean-Baptiste de La Rochefoucauld',
    sex: Sex.female,
  );
  final other = candidate('basile', name: 'Marie-Antoinette Beauregard');
  final third = candidate('camille', name: 'Pierre-Emmanuel Saint-Exupéry');
  final small = candidate('dorian', name: 'Dorian Vasseur');
  final everyone = {
    long.id: long,
    other.id: other,
    third.id: third,
    small.id: small,
  };
  final fortnight = _fortnight();

  for (final phone in _screens) {
    group(phone.name, () {
      /// A [whole] page gets the height to show all it holds, since a list
      /// builds only what shows.
      Future<void> pumpScreen(
        WidgetTester tester,
        Widget screen, {
        bool whole = false,
      }) async {
        tester.view
          ..physicalSize = whole ? Size(phone.size.width, 20000) : phone.size
          ..devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = phone.textScale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(routed(screen));
        await tester.pump();
      }

      Future<void> pumpHome(
        WidgetTester tester,
        HomeState state, {
        bool whole = false,
      }) {
        final bloc = MockHomeBloc();
        when(() => bloc.state).thenReturn(state);
        return pumpScreen(
          tester,
          BlocProvider<HomeBloc>.value(value: bloc, child: const HomeView()),
          whole: whole,
        );
      }

      /// The morning after [fortnight], its results under the vote.
      HomeLoaded morning() {
        return HomeLoaded(
          today: today(
            open: openRound(),
            lastClosure: const Closure(day: '2027-01-11', round: 2),
          ),
          deadline: DateTime.now().add(const Duration(hours: 8, minutes: 58)),
          live: const Live(round: 1, voters: 1234567),
          latest: fortnight.last,
          history: fortnight,
          candidates: everyone,
          myDay: null,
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

        _expectHolds(tester);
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

        _expectHolds(tester);
      });

      testWidgets('the first round of last night holds', (tester) async {
        await pumpHome(tester, morning(), whole: true);

        expect(find.text('Hier soir'), findsOneWidget);
        _expectHolds(tester, cutNames: phone.textScale == 1);
      });

      testWidgets('the duel of last night holds', (tester) async {
        await pumpHome(tester, morning(), whole: true);
        await tester.tap(find.text('2nd tour').last);
        await tester.pump();

        expect(find.text(percentText(556)), findsOneWidget);
        _expectHolds(tester);
      });

      testWidgets('the sheet of a candidate holds', (tester) async {
        final bloc = MockCandidateBloc();
        when(() => bloc.state).thenReturn(
          CandidateLoaded(
            candidate: long,
            record: computeCandidateRecord(
              long.id,
              fortnight,
              _shifts,
              everyone,
            ),
            candidates: everyone,
          ),
        );
        await pumpScreen(
          tester,
          BlocProvider<CandidateBloc>.value(
            value: bloc,
            child: const CandidateView(),
          ),
          whole: true,
        );

        _expectHolds(tester);
      });

      testWidgets('the trends hold', (tester) async {
        final bloc = MockTrendsBloc();
        when(
          () => bloc.state,
        ).thenReturn(TrendsLoaded(trends: _trends, candidates: everyone));
        await pumpScreen(
          tester,
          BlocProvider<TrendsBloc>.value(
            value: bloc,
            child: const TrendsView(),
          ),
          whole: true,
        );

        _expectHolds(tester);
      });

      testWidgets('the first round holds', (tester) async {
        await pumpVote(tester, ballot(1, [long, other, alix]));

        _expectHolds(tester, overlays: true);
      });

      testWidgets('the duel holds', (tester) async {
        await pumpVote(tester, ballot(2, [long, other]));

        _expectHolds(tester, overlays: true);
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

        _expectHolds(tester, overlays: true);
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

        _expectHolds(tester);
      });
    });
  }
}
