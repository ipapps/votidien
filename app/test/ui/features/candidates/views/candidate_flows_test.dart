import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/candidate_record.dart';
import 'package:votidien/domain/models/shifts.dart';
import 'package:votidien/domain/use_cases/rank_day.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/features/candidates/views/candidate_flows.dart';

import '../../../../helpers/fixtures.dart';

const _note =
    'Le lundi 11 janvier, au 1er tour, comparé au vote précédent de chacun.';
const _still = 'Pas encore de mouvement.';

VoterFlow _flow(String to, int voters, {int? shareTenths}) {
  return VoterFlow(
    fromId: 'alix',
    toId: to,
    voters: voters,
    shareTenths: shareTenths ?? voters * 10,
  );
}

CandidateRecord _record({
  String? flowsDay = '2027-01-11',
  VoterFlow? stayed,
  List<VoterFlow> departures = const [],
  int arrivals = 0,
  Loyalty? loyalty,
}) {
  return CandidateRecord(
    latest: null,
    evenings: const [],
    shares: const [],
    duels: 0,
    duelEvenings: 0,
    wins: 0,
    flowsDay: flowsDay,
    stayed: stayed,
    departures: departures,
    arrivals: arrivals,
    loyalty: loyalty,
  );
}

void main() {
  Future<void> pumpFlows(
    WidgetTester tester,
    CandidateRecord record, {
    Candidate? of,
    Map<String, Candidate>? candidates,
  }) async {
    // Tall enough for every row at once.
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      themed(
        Scaffold(
          body: SingleChildScrollView(
            child: CandidateFlows(
              candidate: of ?? alix,
              record: record,
              candidates: candidates ?? candidatesById,
            ),
          ),
        ),
      ),
    );
  }

  group('no movement', () {
    testWidgets('before any flow, it says so, under its title', (
      tester,
    ) async {
      await pumpFlows(
        tester,
        _record(
          flowsDay: null,
          stayed: _flow('alix', 30),
          departures: [_flow('basile', 12)],
          arrivals: 4,
        ),
      );

      expect(find.text("D'un vote à l'autre"), findsOneWidget);
      expect(find.text(_still), findsOneWidget);
      expect(find.text(_note), findsNothing);
      expect(find.text('Restés avec lui'), findsNothing);
      expect(find.text('Basile Renard'), findsNothing);
      expect(find.text("Venus d'autres candidats"), findsNothing);
    });

    testWidgets('a day where nobody left or came says so too', (
      tester,
    ) async {
      await pumpFlows(tester, _record());

      expect(find.text(_still), findsOneWidget);
      expect(find.text(_note), findsNothing);
    });
  });

  group('a day with movement', () {
    testWidgets('voters who left, and none who came', (tester) async {
      await pumpFlows(
        tester,
        _record(
          stayed: _flow('alix', 30, shareTenths: 714),
          departures: [_flow('basile', 12, shareTenths: 286)],
        ),
      );

      expect(find.text(_still), findsNothing);
      expect(find.text(_note), findsOneWidget);
      expect(find.text('Restés avec lui'), findsOneWidget);
      expect(find.text(votersText(30)), findsOneWidget);
      expect(find.text(percentText(714)), findsOneWidget);
      expect(find.text('Basile Renard'), findsOneWidget);
      expect(find.text('${votersText(12)} partis vers lui'), findsOneWidget);
      expect(find.text(percentText(286)), findsOneWidget);
      expect(find.text("Venus d'autres candidats"), findsNothing);
    });

    testWidgets('voters who came, and none who left', (tester) async {
      await pumpFlows(tester, _record(arrivals: 7));

      expect(find.text(_still), findsNothing);
      expect(find.text(_note), findsOneWidget);
      expect(find.text('Restés avec lui'), findsNothing);
      expect(find.text("Venus d'autres candidats"), findsOneWidget);
      expect(find.text('${votersText(7)} vers lui'), findsOneWidget);
      expect(find.text(signedText(7)), findsOneWidget);
    });

    testWidgets('a woman keeps her voters, and gains some', (tester) async {
      await pumpFlows(
        tester,
        _record(stayed: _flow('camille', 5), arrivals: 3),
        of: camille,
      );

      expect(find.text('Restés avec elle'), findsOneWidget);
      expect(find.text('${votersText(3)} vers elle'), findsOneWidget);
      expect(find.text('Restés avec lui'), findsNothing);
    });

    testWidgets('each departure says towards whom', (tester) async {
      await pumpFlows(
        tester,
        _record(departures: [_flow('camille', 9), _flow('basile', 4)]),
      );

      expect(find.text('Camille Aubert'), findsOneWidget);
      expect(find.text('${votersText(9)} partis vers elle'), findsOneWidget);
      expect(find.text('Basile Renard'), findsOneWidget);
      expect(find.text('${votersText(4)} partis vers lui'), findsOneWidget);
    });

    testWidgets('a candidate missing from the list is skipped', (
      tester,
    ) async {
      await pumpFlows(
        tester,
        _record(departures: [_flow('zoe', 9), _flow('basile', 4)]),
      );

      expect(find.textContaining(votersText(9)), findsNothing);
      expect(find.text('${votersText(4)} partis vers lui'), findsOneWidget);
      expect(find.text("Vers d'autres candidats"), findsNothing);
    });
  });

  group('many departures', () {
    final ids = ['d', 'e', 'f', 'g', 'h', 'i', 'j'];
    final many = {
      ...candidatesById,
      for (final id in ids) id: candidate(id),
    };

    testWidgets('five are named, the rest go together', (tester) async {
      final departures = [
        for (final (index, id) in ids.indexed) _flow(id, 20 - index),
      ];
      final record = _record(departures: departures);
      await pumpFlows(tester, record, candidates: many);

      for (final id in ids.take(5)) {
        expect(find.text('Nom $id'), findsOneWidget);
      }
      expect(find.text('Nom i'), findsNothing);
      expect(find.text('Nom j'), findsNothing);
      expect(find.text("Vers d'autres candidats"), findsOneWidget);
      expect(find.text(votersText(15 + 14)), findsOneWidget);
      expect(find.text(percentText(shareTenthsOf(29, 119))), findsOneWidget);
    });

    testWidgets('five alone leave nobody to put together', (tester) async {
      final departures = [
        for (final (index, id) in ids.take(5).indexed) _flow(id, 20 - index),
      ];
      await pumpFlows(
        tester,
        _record(departures: departures),
        candidates: many,
      );

      expect(find.text('Nom h'), findsOneWidget);
      expect(find.text("Vers d'autres candidats"), findsNothing);
    });
  });

  group('the faithful', () {
    const loyalty = Loyalty(
      candidateId: 'alix',
      loyal: 1234,
      voters: 2000,
      shareTenths: 617,
    );

    testWidgets('are counted, even before any movement', (tester) async {
      await pumpFlows(tester, _record(flowsDay: null, loyalty: loyalty));

      expect(find.text(_still), findsOneWidget);
      expect(find.text('Fidèles'), findsOneWidget);
      expect(
        find.text(
          '${thousandsText(1234)} sur ${votersText(2000)}, '
          'sans jamais changer',
        ),
        findsOneWidget,
      );
      expect(find.text(percentText(617)), findsOneWidget);
    });

    testWidgets('are absent without a measure', (tester) async {
      await pumpFlows(tester, _record(arrivals: 2));

      expect(find.text('Fidèles'), findsNothing);
    });
  });
}
