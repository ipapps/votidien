import 'dart:math';

import 'package:flutter/material.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/data/repositories/reminder_repository.dart';
import 'package:votidien/data/repositories/results_repository.dart';
import 'package:votidien/data/repositories/session_repository.dart';
import 'package:votidien/data/repositories/today_repository.dart';
import 'package:votidien/data/repositories/vote_repository.dart';
import 'package:votidien/data/repositories/web_session_repository.dart';
import 'package:votidien/data/repositories/web_vote_repository.dart';
import 'package:votidien/data/services/public_files_client.dart';
import 'package:votidien/data/services/secure_store.dart';
import 'package:votidien/data/services/vote_api_client.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/reminder.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/domain/models/shifts.dart';
import 'package:votidien/domain/models/today.dart';
import 'package:votidien/ui/core/text_scaling.dart';
import 'package:votidien/ui/core/theme.dart';

import 'still_animations.dart';

class MockCandidateRepository extends Mock implements CandidateRepository {}

class MockTodayRepository extends Mock implements TodayRepository {}

class MockResultsRepository extends Mock implements ResultsRepository {}

class MockSessionRepository extends Mock implements SessionRepository {}

class MockVoteRepository extends Mock implements VoteRepository {}

class MockWebSessionRepository extends Mock implements WebSessionRepository {}

class MockWebVoteRepository extends Mock implements WebVoteRepository {}

class MockReminderRepository extends Mock implements ReminderRepository {}

class MockPublicFilesClient extends Mock implements PublicFilesClient {}

class MockVoteApiClient extends Mock implements VoteApiClient {}

class MockSecureStore extends Mock implements SecureStore {}

/// Always draws zero, so that delays and shuffles can be predicted.
class ZeroRandom implements Random {
  @override
  bool nextBool() => false;

  @override
  double nextDouble() => 0;

  @override
  int nextInt(int max) => 0;
}

/// Always draws the largest value, so that a test sees how far a spread goes.
class LastRandom implements Random {
  @override
  bool nextBool() => true;

  @override
  double nextDouble() => 1;

  @override
  int nextInt(int max) => max - 1;
}

Candidate candidate(
  String id, {
  String? name,
  Sex sex = Sex.male,
  bool active = true,
  Uri? logoUrl,
  Uri? photoUrl,
  DateTime? birthDate,
}) {
  return Candidate(
    id: id,
    name: name ?? 'Nom $id',
    sex: sex,
    birthDate: birthDate ?? DateTime(1970, 3, 9),
    party: 'Parti $id',
    logoUrl: logoUrl,
    photoUrl: photoUrl ?? Uri.parse('https://cdn.test/photos/$id.png'),
    programUrl: Uri.parse('https://example.org/$id'),
    active: active,
  );
}

final Candidate alix = candidate('alix', name: 'Alix Moreau');
final Candidate basile = candidate('basile', name: 'Basile Renard');
final Candidate camille = candidate(
  'camille',
  name: 'Camille Aubert',
  sex: Sex.female,
);

final Map<String, Candidate> candidatesById = {
  alix.id: alix,
  basile.id: basile,
  camille.id: camille,
};

const hours = VotingHours(
  opens: '08:00',
  firstCloses: '18:00',
  secondCloses: '20:00',
);

final serverNow = DateTime.utc(2027, 1, 12, 9);

OpenRound openRound({int round = 1, DateTime? closes}) {
  return OpenRound(
    round: round,
    closesAt: round == 1 ? '18:00' : '20:00',
    closesAtInstant: closes ?? DateTime.utc(2027, 1, 12, 17),
  );
}

Today today({
  String day = '2027-01-12',
  AppStatus status = AppStatus.active,
  bool duelOnly = false,
  OpenRound? open,
  Duel? duel,
  Closure? lastClosure,
  DateTime? serverTime,
  List<Reminder> reminders = const [],
}) {
  return Today(
    day: day,
    status: status,
    duelOnly: duelOnly,
    hours: hours,
    openRound: open,
    duel: duel,
    lastClosure: lastClosure,
    serverTime: serverTime ?? serverNow,
    reminders: reminders,
  );
}

const firstRound = RoundResult(
  round: 1,
  voters: 10,
  ranking: [
    Place(candidateId: 'alix', votes: 6, shareTenths: 600),
    Place(candidateId: 'basile', votes: 3, shareTenths: 300),
    Place(candidateId: 'camille', votes: 1, shareTenths: 100),
  ],
);

const secondRound = RoundResult(
  round: 2,
  voters: 10,
  ranking: [
    Place(candidateId: 'alix', votes: 6, shareTenths: 600),
    Place(candidateId: 'basile', votes: 4, shareTenths: 400),
  ],
);

const dayWithFirstRound = DayResult(
  day: '2027-01-12',
  winnerId: null,
  rounds: [firstRound],
);

const closedDay = DayResult(
  day: '2027-01-11',
  winnerId: 'alix',
  rounds: [firstRound, secondRound],
);

const voterFlow = VoterFlow(
  fromId: 'alix',
  toId: 'basile',
  voters: 12,
  shareTenths: 120,
);

const shiftsOfDay = Shifts(
  day: '2027-01-11',
  daily: [voterFlow],
  transfers: [
    VoterFlow(fromId: 'camille', toId: 'alix', voters: 2, shareTenths: 500),
  ],
  loyalty: [
    Loyalty(candidateId: 'alix', loyal: 30, voters: 40, shareTenths: 750),
  ],
);

/// A screen under test, with the real theme.
Widget themed(Widget child) {
  return MaterialApp(
    theme: buildTheme(),
    // As in the app: the text grows no more than the screens allow.
    builder: (context, child) =>
        stillAnimations(context, LimitedTextScaling(child: child!)),
    home: child,
  );
}
