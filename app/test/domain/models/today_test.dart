import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/reminder.dart';
import 'package:votidien/domain/models/today.dart';

import '../../helpers/equality.dart';
import '../../helpers/fixtures.dart';

/// A day with every field set, so that each one can be changed alone.
Today fullDay({
  String day = '2027-01-12',
  AppStatus status = AppStatus.active,
  bool duelOnly = false,
  VotingHours votingHours = hours,
  int round = 1,
  String second = 'basile',
  int closedRound = 2,
  DateTime? serverTime,
  ReminderKind reminder = ReminderKind.voteOpens,
}) {
  return Today(
    day: day,
    status: status,
    duelOnly: duelOnly,
    hours: votingHours,
    openRound: openRound(round: round),
    duel: Duel(first: 'alix', second: second),
    lastClosure: Closure(day: '2027-01-11', round: closedRound),
    serverTime: serverTime ?? serverNow,
    reminders: [Reminder(at: serverNow, kind: reminder)],
  );
}

void main() {
  test('the deadline follows the server, even with a wrong phone clock', () {
    final later = today(open: openRound(), serverTime: serverNow);

    final phoneAnHourLate = serverNow.subtract(const Duration(hours: 1));

    expect(
      later.deadline(phoneAnHourLate),
      DateTime.utc(2027, 1, 12, 16),
    );
  });

  test('there is no deadline without an open round', () {
    expect(today().deadline(serverNow), isNull);
  });

  test('two answers with the same values are equal', () {
    bool voted(String flag) => flag == 'oui';

    expect(
      MyDay(
        votedRound1: voted('oui'),
        votedRound2: false,
        renewing: false,
      ),
      MyDay(
        votedRound1: voted('oui'),
        votedRound2: false,
        renewing: false,
      ),
    );
  });

  test('a duel gives its two candidates', () {
    const duel = Duel(first: 'a', second: 'b');

    expect(duel.candidateIds, ['a', 'b']);
  });

  test('my day answers for each round', () {
    const myDay = MyDay(
      votedRound1: true,
      votedRound2: false,
      renewing: false,
    );

    expect(myDay.hasVoted(1), isTrue);
    expect(myDay.hasVoted(2), isFalse);
  });

  test('a round is done once voted, and the first round while renewing', () {
    MyDay myDay({required bool voted, required bool renewing}) {
      return MyDay(
        votedRound1: voted,
        votedRound2: voted,
        renewing: renewing,
      );
    }

    final voted = myDay(voted: true, renewing: false);
    final renewing = myDay(voted: false, renewing: true);
    final idle = myDay(voted: false, renewing: false);

    expect([voted.isDone(1), voted.isDone(2)], [true, true]);
    expect([renewing.isDone(1), renewing.isDone(2)], [true, false]);
    expect([idle.isDone(1), idle.isDone(2)], [false, false]);
  });

  test('the live count may already hold a voter, or their renewal', () {
    const voted = MyDay(votedRound1: true, votedRound2: false, renewing: false);
    const renewing = MyDay(
      votedRound1: false,
      votedRound2: false,
      renewing: true,
    );

    expect([voted.mayBeCounted(1), voted.mayBeCounted(2)], [true, false]);
    expect([renewing.mayBeCounted(1), renewing.mayBeCounted(2)], [true, true]);
  });

  group('each field tells two values apart', () {
    test('in the voting hours', () {
      expectEachFieldCounts(hours, const [
        VotingHours(
          opens: '09:00',
          firstCloses: '18:00',
          secondCloses: '20:00',
        ),
        VotingHours(
          opens: '08:00',
          firstCloses: '19:00',
          secondCloses: '20:00',
        ),
        VotingHours(
          opens: '08:00',
          firstCloses: '18:00',
          secondCloses: '21:00',
        ),
      ]);
    });

    test('in the open round', () {
      final instant = DateTime.utc(2027, 1, 12, 17);
      final base = OpenRound(
        round: 1,
        closesAt: '18:00',
        closesAtInstant: instant,
      );

      expect(
        OpenRound(round: 1, closesAt: '18:00', closesAtInstant: instant),
        base,
      );
      expectEachFieldCounts(base, [
        OpenRound(round: 2, closesAt: '18:00', closesAtInstant: instant),
        OpenRound(round: 1, closesAt: '20:00', closesAtInstant: instant),
        const OpenRound(round: 1, closesAt: '18:00', closesAtInstant: null),
      ]);
    });

    test('in the duel', () {
      expectEachFieldCounts(const Duel(first: 'a', second: 'b'), const [
        Duel(first: 'c', second: 'b'),
        Duel(first: 'a', second: 'c'),
      ]);
    });

    test('in the closure', () {
      expectEachFieldCounts(const Closure(day: '2027-01-11', round: 1), const [
        Closure(day: '2027-01-12', round: 1),
        Closure(day: '2027-01-11', round: 2),
      ]);
    });

    test('in the day', () {
      expect(fullDay(), fullDay());
      expectEachFieldCounts(fullDay(), [
        fullDay(day: '2027-01-13'),
        fullDay(status: AppStatus.paused),
        fullDay(duelOnly: true),
        fullDay(
          votingHours: const VotingHours(
            opens: '07:00',
            firstCloses: '18:00',
            secondCloses: '20:00',
          ),
        ),
        fullDay(round: 2),
        fullDay(second: 'camille'),
        fullDay(closedRound: 1),
        fullDay(serverTime: DateTime.utc(2027, 1, 12, 10)),
        fullDay(reminder: ReminderKind.duelOpens),
      ]);
    });

    test('in the live count', () {
      expectEachFieldCounts(const Live(round: 1, voters: 10), const [
        Live(round: 2, voters: 10),
        Live(round: 1, voters: 11),
      ]);
    });

    test('in my day', () {
      const base = MyDay(
        votedRound1: false,
        votedRound2: false,
        renewing: false,
      );

      expectEachFieldCounts(base, [
        const MyDay(votedRound1: true, votedRound2: false, renewing: false),
        const MyDay(votedRound1: false, votedRound2: true, renewing: false),
        const MyDay(votedRound1: false, votedRound2: false, renewing: true),
        MyDay(
          votedRound1: false,
          votedRound2: false,
          renewing: false,
          renewalEndsAt: DateTime.utc(2027, 1, 19, 19),
        ),
      ]);
    });
  });
}
