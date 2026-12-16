import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/ui/core/candidate_row.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/features/vote/bloc/vote_bloc.dart';
import 'package:votidien/ui/features/vote/views/blank_card.dart';

import '../../../../helpers/fixtures.dart';

class MockVoteBloc extends MockBloc<VoteEvent, VoteState> implements VoteBloc {}

void main() {
  late MockVoteBloc bloc;

  Future<void> pumpCard(WidgetTester tester, {required bool selected}) async {
    await tester.pumpWidget(
      themed(
        BlocProvider<VoteBloc>.value(
          value: bloc,
          child: Scaffold(body: BlankCard(selected: selected)),
        ),
      ),
    );
  }

  /// The card itself, not the Material of the page around it.
  Material card(WidgetTester tester) {
    return tester.widget<Material>(
      find.descendant(
        of: find.byType(BlankCard),
        matching: find.byType(Material),
      ),
    );
  }

  setUp(() => bloc = MockVoteBloc());

  testWidgets('free, it reads like the names, blue on white', (tester) async {
    await pumpCard(tester, selected: false);

    final text = tester.widget<Text>(find.text('Vote blanc'));
    expect(text.style, candidateNameStyle(baroBlue));
    expect(card(tester).color, baroWhite);
  });

  testWidgets('picked, it turns white on blue', (tester) async {
    await pumpCard(tester, selected: true);

    final text = tester.widget<Text>(find.text('Vote blanc'));
    expect(text.style, candidateNameStyle(baroWhite));
    expect(card(tester).color, baroBlue);
  });

  testWidgets('a screen reader hears a button, not selected', (tester) async {
    await pumpCard(tester, selected: false);

    expect(
      tester.getSemantics(find.text('Vote blanc')),
      isSemantics(label: 'Vote blanc', isButton: true, isSelected: false),
    );
  });

  testWidgets('a screen reader hears it picked', (tester) async {
    await pumpCard(tester, selected: true);

    expect(
      tester.getSemantics(find.text('Vote blanc')),
      isSemantics(label: 'Vote blanc', isButton: true, isSelected: true),
    );
  });

  testWidgets('a tap picks it', (tester) async {
    await pumpCard(tester, selected: false);

    await tester.tap(find.text('Vote blanc'));

    verify(() => bloc.add(const VoteBlankPicked())).called(1);
  });

  testWidgets('a second tap lets it go', (tester) async {
    await pumpCard(tester, selected: true);

    await tester.tap(find.text('Vote blanc'));

    verify(() => bloc.add(const VoteBlankPicked())).called(1);
  });
}
