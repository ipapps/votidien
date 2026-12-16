import 'dart:io';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/today.dart';
import 'package:votidien/ui/features/home/bloc/home_bloc.dart';
import 'package:votidien/ui/features/home/views/home_page.dart';
import 'package:votidien/ui/features/vote/bloc/vote_bloc.dart';
import 'package:votidien/ui/features/vote/views/vote_page.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/routed.dart';

class MockHomeBloc extends MockBloc<HomeEvent, HomeState> implements HomeBloc {}

class MockVoteBloc extends MockBloc<VoteEvent, VoteState> implements VoteBloc {}

Future<void> _loadFont(String family, String file) async {
  final bytes = File('assets/fonts/$file').readAsBytesSync();
  final loader = FontLoader(family)
    ..addFont(Future.value(ByteData.sublistView(bytes)));
  await loader.load();
}

/// A real long name, on the smallest iPhone, with the text enlarged: a screen
/// that overflows fails its test here. The real fonts matter, since Anton is
/// far narrower than the square font of the tests.
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _loadFont('Anton', 'Anton-Regular.ttf');
    await _loadFont('Archivo', 'Archivo.ttf');
  });

  final long = candidate(
    'long',
    name: 'Jean-Baptiste de La Rochefoucauld',
    sex: Sex.female,
  );
  final other = candidate('other', name: 'Marie-Antoinette Beauregard');

  void smallPhone(WidgetTester tester) {
    tester.view
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  VoteBallot ballot(int round, List<Candidate> candidates) {
    return VoteBallot(
      day: '2027-01-12',
      round: round,
      closesAt: '18:00',
      deadline: DateTime.now().add(const Duration(hours: 3)),
      candidates: candidates,
      pickedId: 'long',
      renew: true,
    );
  }

  Future<void> pumpBallot(WidgetTester tester, VoteState state) async {
    final bloc = MockVoteBloc();
    when(() => bloc.state).thenReturn(state);
    smallPhone(tester);
    await tester.pumpWidget(
      routed(
        BlocProvider<VoteBloc>.value(value: bloc, child: const VoteView()),
      ),
    );
    await tester.pump();
  }

  testWidgets('the home screen holds', (tester) async {
    final bloc = MockHomeBloc();
    when(() => bloc.state).thenReturn(
      HomeLoaded(
        today: today(open: openRound()),
        deadline: DateTime.now().add(const Duration(hours: 3)),
        live: const Live(round: 1, voters: 1234567),
        latest: null,
        candidates: const {},
        myDay: const MyDay(
          votedRound1: true,
          votedRound2: false,
          renewing: true,
        ),
      ),
    );
    smallPhone(tester);

    await tester.pumpWidget(
      routed(
        BlocProvider<HomeBloc>.value(value: bloc, child: const HomeView()),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('the first round holds', (tester) async {
    await pumpBallot(tester, ballot(1, [long, other, alix]));

    expect(tester.takeException(), isNull);
  });

  testWidgets('the duel holds', (tester) async {
    await pumpBallot(tester, ballot(2, [long, other]));

    expect(tester.takeException(), isNull);
  });
}
