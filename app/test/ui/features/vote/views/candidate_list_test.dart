import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/domain/models/ballot_choice.dart';
import 'package:votidien/ui/core/dashed_line.dart';
import 'package:votidien/ui/core/portrait.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/features/vote/bloc/vote_bloc.dart';
import 'package:votidien/ui/features/vote/views/ballot.dart';
import 'package:votidien/ui/features/vote/views/blank_card.dart';
import 'package:votidien/ui/features/vote/views/candidate_list.dart';

import '../../../../helpers/fixtures.dart';

class MockVoteBloc extends MockBloc<VoteEvent, VoteState> implements VoteBloc {}

void main() {
  late MockVoteBloc bloc;

  VoteBallot ballot({
    BallotChoice? lastChoice,
    String? pickedId,
    bool blankPicked = false,
  }) {
    return VoteBallot(
      day: '2027-01-12',
      round: 1,
      closesAt: '18:00',
      deadline: null,
      candidates: [alix, basile, camille],
      lastChoice: lastChoice,
      pickedId: pickedId,
      blankPicked: blankPicked,
    );
  }

  Future<void> pumpList(WidgetTester tester, VoteBallot ballot) async {
    // Tall enough for the whole list, the blank vote included.
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      themed(
        BlocProvider<VoteBloc>.value(
          value: bloc,
          child: Scaffold(body: CandidateList(ballot: ballot)),
        ),
      ),
    );
  }

  double topOf(WidgetTester tester, Finder finder) {
    return tester.getTopLeft(finder).dy;
  }

  Color? colorOf(WidgetTester tester, String text) {
    return tester.widget<Text>(find.text(text)).style?.color;
  }

  setUp(() => bloc = MockVoteBloc());

  group('without a last vote', () {
    testWidgets('every candidate, in the order drawn, then the blank vote', (
      tester,
    ) async {
      await pumpList(tester, ballot());

      final tops = [
        for (final name in ['Moreau', 'Renard', 'Aubert', 'Vote blanc'])
          topOf(tester, find.text(name)),
      ];
      expect(tops, orderedEquals([...tops]..sort()));
      expect(tops.toSet(), hasLength(4));
      expect(find.text('Vote blanc'), findsOneWidget);
    });

    testWidgets('no title and no line', (tester) async {
      await pumpList(tester, ballot());

      expect(find.text('Votre dernier vote'), findsNothing);
      expect(find.byType(DashedLine), findsNothing);
    });

    testWidgets('the first card opens the list, and no two cards touch', (
      tester,
    ) async {
      await pumpList(tester, ballot());

      final cards = [
        for (final card in find.byType(BallotCard).evaluate())
          tester.getRect(find.byWidget(card.widget)),
        tester.getRect(find.byType(BlankCard)),
      ];
      expect(cards, hasLength(4));
      expect(cards.first.top, topOf(tester, find.byType(CandidateList)));
      for (final (index, card) in cards.skip(1).indexed) {
        expect(card.top, greaterThan(cards[index].bottom));
      }
    });

    testWidgets('a last candidate gone from the ballot is not offered', (
      tester,
    ) async {
      await pumpList(tester, ballot(lastChoice: const CandidateChoice('zoe')));

      expect(find.text('Votre dernier vote'), findsNothing);
      expect(find.byType(DashedLine), findsNothing);
      expect(find.text('Vote blanc'), findsOneWidget);
    });
  });

  group('the last candidate', () {
    testWidgets('comes first, under its title, set apart from the rest', (
      tester,
    ) async {
      await pumpList(
        tester,
        ballot(lastChoice: const CandidateChoice('basile')),
      );

      final title = topOf(tester, find.text('Votre dernier vote'));
      final last = topOf(tester, find.text('Renard'));
      final line = topOf(tester, find.byType(DashedLine));
      final rest = topOf(tester, find.text('Moreau'));
      final blank = topOf(tester, find.text('Vote blanc'));
      expect(title, lessThan(last));
      expect(last, lessThan(line));
      expect(line, lessThan(rest));
      expect(rest, lessThan(topOf(tester, find.text('Aubert'))));
      expect(topOf(tester, find.text('Aubert')), lessThan(blank));
    });

    testWidgets('is not repeated below, and the others all stay', (
      tester,
    ) async {
      await pumpList(
        tester,
        ballot(lastChoice: const CandidateChoice('basile')),
      );

      expect(find.text('Renard'), findsOneWidget);
      expect(find.text('Moreau'), findsOneWidget);
      expect(find.text('Aubert'), findsOneWidget);
      expect(find.text('Vote blanc'), findsOneWidget);
    });

    testWidgets('its title is a heading', (tester) async {
      await pumpList(
        tester,
        ballot(lastChoice: const CandidateChoice('basile')),
      );

      expect(
        tester.getSemantics(find.text('Votre dernier vote')),
        isSemantics(label: 'Votre dernier vote', isHeader: true),
      );
    });

    testWidgets('a tap picks it', (tester) async {
      await pumpList(
        tester,
        ballot(lastChoice: const CandidateChoice('basile')),
      );

      await tester.tap(find.text('Renard'));

      verify(() => bloc.add(const VoteCandidatePicked('basile'))).called(1);
    });
  });

  group('a last blank vote', () {
    testWidgets('comes first, under its title, and leaves the bottom', (
      tester,
    ) async {
      await pumpList(tester, ballot(lastChoice: const BlankChoice()));

      expect(find.text('Vote blanc'), findsOneWidget);
      expect(find.text('Votre dernier vote'), findsOneWidget);
      expect(find.byType(DashedLine), findsOneWidget);
      final blank = topOf(tester, find.text('Vote blanc'));
      expect(blank, lessThan(topOf(tester, find.byType(DashedLine))));
      expect(blank, lessThan(topOf(tester, find.text('Moreau'))));
    });

    testWidgets('every candidate stays below', (tester) async {
      await pumpList(tester, ballot(lastChoice: const BlankChoice()));

      expect(find.text('Moreau'), findsOneWidget);
      expect(find.text('Renard'), findsOneWidget);
      expect(find.text('Aubert'), findsOneWidget);
    });
  });

  group('a card', () {
    testWidgets('shows the portrait, the name on two lines and the party', (
      tester,
    ) async {
      await pumpList(tester, ballot());

      expect(find.byType(Portrait), findsNWidgets(3));
      expect(
        topOf(tester, find.text('Alix')),
        lessThan(topOf(tester, find.text('Moreau'))),
      );
      expect(find.text('Parti alix'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Alix Moreau')), findsWidgets);
    });

    testWidgets('free, it is blue on white', (tester) async {
      await pumpList(tester, ballot());

      expect(colorOf(tester, 'Moreau'), baroBlue);
      expect(colorOf(tester, 'Parti alix'), baroMuted);
    });

    testWidgets('picked, it is white on blue, and only that one', (
      tester,
    ) async {
      await pumpList(tester, ballot(pickedId: 'alix'));

      expect(colorOf(tester, 'Moreau'), baroWhite);
      expect(colorOf(tester, 'Parti alix'), baroWhite);
      expect(colorOf(tester, 'Renard'), baroBlue);
      expect(colorOf(tester, 'Parti basile'), baroMuted);
    });

    testWidgets('picked, it is announced as selected', (tester) async {
      await pumpList(tester, ballot(pickedId: 'alix'));

      expect(
        tester.getSemantics(find.bySemanticsLabel(RegExp('Alix Moreau')).first),
        isSemantics(isSelected: true, isButton: true),
      );
      expect(
        tester.getSemantics(
          find.bySemanticsLabel(RegExp('Basile Renard')).first,
        ),
        isSemantics(isSelected: false, isButton: true),
      );
    });

    testWidgets('a tap picks it', (tester) async {
      await pumpList(tester, ballot());

      await tester.tap(find.text('Aubert'));

      verify(() => bloc.add(const VoteCandidatePicked('camille'))).called(1);
    });
  });

  group('the blank vote', () {
    testWidgets('picked, it is selected', (tester) async {
      await pumpList(tester, ballot(blankPicked: true));

      expect(tester.widget<BlankCard>(find.byType(BlankCard)).selected, isTrue);
      expect(colorOf(tester, 'Moreau'), baroBlue);
    });

    testWidgets('free, it is not', (tester) async {
      await pumpList(tester, ballot());

      expect(
        tester.widget<BlankCard>(find.byType(BlankCard)).selected,
        isFalse,
      );
    });

    testWidgets('a tap picks it', (tester) async {
      await pumpList(tester, ballot());

      await tester.tap(find.text('Vote blanc'));

      verify(() => bloc.add(const VoteBlankPicked())).called(1);
    });
  });
}
