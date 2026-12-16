import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/data/repositories/reminder_repository.dart';
import 'package:votidien/data/services/reminder_service.dart';
import 'package:votidien/domain/models/reminder.dart';

import '../../helpers/fixtures.dart';

class MockReminderService extends Mock implements ReminderService {}

/// Always draws the highest value.
class HighestRandom implements Random {
  @override
  bool nextBool() => true;

  @override
  double nextDouble() => 1;

  @override
  int nextInt(int max) => max - 1;
}

void main() {
  late MockReminderService service;
  late MockSecureStore store;
  String? storedEnd;

  const day = '2027-01-12';
  final now = DateTime.utc(2027, 1, 12, 9);
  final opening = Reminder(
    at: DateTime.utc(2027, 1, 13, 7),
    kind: ReminderKind.voteOpens,
  );
  final results = Reminder(
    at: DateTime.utc(2027, 1, 12, 17),
    kind: ReminderKind.firstResults,
  );

  final end = DateTime.utc(2027, 1, 19, 19);

  ReminderRepository build({Random? random}) {
    return ReminderRepository(
      service: service,
      store: store,
      now: () => now,
      random: random ?? ZeroRandom(),
    );
  }

  void enabled({required bool on}) {
    when(
      () => store.read('reminders_enabled'),
    ).thenAnswer((_) async => on ? 'yes' : null);
  }

  List<Reminder> programmed() {
    return verify(() => service.replaceAll(captureAny())).captured.single
        as List<Reminder>;
  }

  setUpAll(() => registerFallbackValue(<Reminder>[]));

  setUp(() {
    service = MockReminderService();
    store = MockSecureStore();
    storedEnd = null;
    enabled(on: true);
    when(() => store.read('renewal_end')).thenAnswer((_) async => storedEnd);
    when(() => service.replaceAll(any())).thenAnswer((_) async {});
    when(service.cancelAll).thenAnswer((_) async {});
    when(service.requestPermission).thenAnswer((_) async => true);
    when(() => store.write(any(), any())).thenAnswer((_) async {});
    when(() => store.delete(any())).thenAnswer((_) async {});
    when(() => store.write('renewal_end', any())).thenAnswer((call) async {
      storedEnd = call.positionalArguments[1] as String;
    });
    when(() => store.delete('renewal_end')).thenAnswer((_) async {
      storedEnd = null;
    });
  });

  group('state', () {
    test('reminders are off at first', () async {
      enabled(on: false);

      expect(await build().isEnabled(), isFalse);
    });

    test('a stored choice turns them on', () async {
      expect(await build().isEnabled(), isTrue);
    });

    test('a broken store means off', () async {
      when(() => store.read(any())).thenThrow(Exception('store'));

      expect(await build().isEnabled(), isFalse);
    });
  });

  group('sync', () {
    test('programs nothing while reminders are off', () async {
      enabled(on: false);

      await build().sync([opening], day: day);

      verifyNever(() => service.replaceAll(any()));
    });

    test('programs the list of the day', () async {
      await build().sync([opening, results], day: day);

      expect(programmed(), hasLength(2));
    });

    test('an opening rings on time at the earliest', () async {
      await build().sync([opening], day: day);

      expect(programmed().single.at, opening.at);
    });

    test('an opening rings within five minutes', () async {
      await build(random: HighestRandom()).sync([opening], day: day);

      final delay = programmed().single.at.difference(opening.at);
      expect(delay, const Duration(seconds: 299));
    });

    test('a result waits for its publication', () async {
      await build().sync([results], day: day);

      final delay = programmed().single.at.difference(results.at);
      expect(delay, const Duration(seconds: 20));
    });

    test('a result rings within a minute and twenty seconds', () async {
      await build(random: HighestRandom()).sync([results], day: day);

      final delay = programmed().single.at.difference(results.at);
      expect(delay, const Duration(seconds: 79));
    });

    test('a moment that has passed is left out', () async {
      final past = Reminder(
        at: now.subtract(const Duration(hours: 1)),
        kind: ReminderKind.voteOpens,
      );

      await build().sync([past, results], day: day);

      expect(programmed().single.kind, ReminderKind.firstResults);
    });

    test('a moment that lands exactly now is left out', () async {
      final exact = Reminder(
        at: now.subtract(const Duration(seconds: 20)),
        kind: ReminderKind.firstResults,
      );

      await build().sync([exact], day: day);

      expect(programmed(), isEmpty);
    });

    test('the same list changes nothing', () async {
      final repository = build();

      await repository.sync([opening, results], day: day);
      await repository.sync([opening, results], day: day);

      verify(() => service.replaceAll(any())).called(1);
    });

    test('a new list replaces the old one', () async {
      final repository = build();

      await repository.sync([opening], day: day);
      await repository.sync([results], day: day);
      await repository.sync([results, opening], day: day);

      verify(() => service.replaceAll(any())).called(3);
    });

    test('an empty list clears what was programmed', () async {
      final repository = build();

      await repository.sync([opening], day: day);
      await repository.sync(const [], day: day);

      verify(() => service.replaceAll(any())).called(2);
    });

    test('an empty list on the first reading still clears', () async {
      await build().sync(const [], day: day);

      verify(() => service.replaceAll(any())).called(1);
    });

    test('an empty list is applied only once', () async {
      final repository = build();

      await repository.sync(const [], day: day);
      await repository.sync(const [], day: day);

      verify(() => service.replaceAll(any())).called(1);
    });

    test('enabling before any reading programs nothing', () async {
      expect(await build().enable(), isTrue);

      expect(programmed(), isEmpty);
    });

    test('a failure never reaches the screen', () async {
      when(() => service.replaceAll(any())).thenThrow(Exception('phone'));

      await expectLater(build().sync([opening], day: day), completes);
    });
  });

  group('the seventh day', () {
    Reminder at(int date, int hour, ReminderKind kind, {int minute = 0}) {
      return Reminder(
        at: DateTime.utc(2027, 1, date, hour, minute),
        kind: kind,
      );
    }

    final week = [
      at(17, 7, ReminderKind.voteOpens),
      at(17, 19, ReminderKind.dayResults),
      at(18, 7, ReminderKind.voteOpens),
      at(18, 17, ReminderKind.firstResults),
      at(18, 19, ReminderKind.dayResults),
    ];

    List<bool> lasts() => [for (final reminder in programmed()) reminder.last];

    test('its first reminder says that the reminders stop', () async {
      await build().sync(week, day: day);

      final list = programmed();
      expect(
        [for (final reminder in list) reminder.last],
        [
          false,
          false,
          true,
          false,
          false,
        ],
      );
      expect(list[2].at, DateTime.utc(2027, 1, 18, 7));
    });

    test('a list that stops sooner says nothing', () async {
      await build().sync(week.take(2).toList(), day: day);

      expect(lasts(), [false, false]);
    });

    test('it counts from the day of the list', () async {
      await build().sync(week, day: '2027-01-11');

      expect(lasts(), [true, false, false, false, false]);
    });

    test('the earliest of the day is the one, in any order', () async {
      await build().sync(week.reversed.toList(), day: day);

      expect(lasts(), [false, false, true, false, false]);
    });

    test('the seventh day starts at midnight, in UTC', () async {
      await build().sync([
        at(17, 23, ReminderKind.dayResults, minute: 59),
        at(18, 0, ReminderKind.voteOpens),
      ], day: day);

      expect(lasts(), [false, true]);
    });

    test('the same list on the same day changes nothing', () async {
      final repository = build();

      await repository.sync(week, day: day);
      await repository.sync(week, day: day);

      verify(() => service.replaceAll(any())).called(1);
    });
  });

  group('enable', () {
    test('asks the phone, remembers, then programs', () async {
      enabled(on: false);
      final repository = build();
      await repository.sync([opening], day: day);

      expect(await repository.enable(), isTrue);

      verify(() => store.write('reminders_enabled', 'yes')).called(1);
      verify(() => service.replaceAll(any())).called(1);
    });

    test('a refusal changes nothing', () async {
      when(service.requestPermission).thenAnswer((_) async => false);

      expect(await build().enable(), isFalse);

      verifyNever(() => store.write(any(), any()));
      verifyNever(() => service.replaceAll(any()));
    });

    test('a failure counts as a refusal', () async {
      when(service.requestPermission).thenThrow(Exception('phone'));

      expect(await build().enable(), isFalse);
    });
  });

  group('the end of a renewal', () {
    test('asks the phone without turning the reminders on', () async {
      await build().askForRenewalEnd();

      verify(service.requestPermission).called(1);
      verifyNever(() => store.write('reminders_enabled', any()));
    });

    test('a refused question never reaches the screen', () async {
      when(service.requestPermission).thenThrow(Exception('phone'));

      await expectLater(build().askForRenewalEnd(), completes);
    });

    test('rings a little after the last closing', () async {
      enabled(on: false);

      await build().syncRenewal(end);

      final [reminder] = programmed();
      expect(reminder.kind, ReminderKind.renewalEnded);
      expect(reminder.at, end.add(const Duration(seconds: 20)));
    });

    test('rings even with the reminders off', () async {
      storedEnd = end.toIso8601String();
      enabled(on: false);

      await build().sync([opening], day: day);

      expect(programmed().single.kind, ReminderKind.renewalEnded);
    });

    test('rings next to the reminders', () async {
      final repository = build();
      await repository.sync([opening], day: day);
      clearInteractions(service);

      await repository.syncRenewal(end);

      expect(programmed().map((reminder) => reminder.kind), [
        ReminderKind.voteOpens,
        ReminderKind.renewalEnded,
      ]);
    });

    test('the same end changes nothing', () async {
      storedEnd = end.toIso8601String();

      await build().syncRenewal(end);

      verifyNever(() => service.replaceAll(any()));
    });

    test('no end clears what was programmed', () async {
      storedEnd = end.toIso8601String();
      enabled(on: false);

      await build().syncRenewal(null);

      expect(storedEnd, isNull);
      expect(programmed(), isEmpty);
    });

    test('an end that has passed is left out', () async {
      enabled(on: false);

      await build().syncRenewal(now.subtract(const Duration(hours: 1)));

      expect(programmed(), isEmpty);
    });

    test('a failure never reaches the screen', () async {
      when(() => service.replaceAll(any())).thenThrow(Exception('phone'));

      await expectLater(build().syncRenewal(end), completes);
    });
  });

  group('disable', () {
    test('forgets the choice and cancels the reminders', () async {
      final repository = build();
      await repository.sync([opening], day: day);
      clearInteractions(service);
      enabled(on: false);

      await repository.disable();

      verify(() => store.delete('reminders_enabled')).called(1);
      expect(programmed(), isEmpty);
    });

    test('keeps the end of the renewal', () async {
      storedEnd = end.toIso8601String();
      enabled(on: false);

      await build().disable();

      expect(programmed().single.kind, ReminderKind.renewalEnded);
    });

    test('a failure never reaches the screen', () async {
      when(() => service.replaceAll(any())).thenThrow(Exception('phone'));

      await expectLater(build().disable(), completes);
    });
  });

  group('one programming at a time', () {
    test('a programming waits for the one before it', () async {
      enabled(on: false);
      final slow = Completer<void>();
      when(() => service.replaceAll(any())).thenAnswer((_) => slow.future);
      final repository = build();
      await repository.sync([opening, results], day: day);
      final renewal = repository.syncRenewal(end);
      await pumpEventQueue();

      enabled(on: true);
      when(() => service.replaceAll(any())).thenAnswer((_) async {});
      final enabling = repository.enable();
      await pumpEventQueue();
      verify(() => service.replaceAll(any())).called(1);

      slow.complete();
      await renewal;
      await enabling;
      expect(programmed().map((reminder) => reminder.kind), [
        ReminderKind.voteOpens,
        ReminderKind.firstResults,
        ReminderKind.renewalEnded,
      ]);
    });

    test('a failed programming lets the next one run', () async {
      when(() => service.replaceAll(any())).thenThrow(Exception('refused'));
      final repository = build();
      await repository.sync([opening], day: day);
      verify(() => service.replaceAll(any())).called(1);
      when(() => service.replaceAll(any())).thenAnswer((_) async {});

      await repository.sync([opening, results], day: day);

      expect(programmed(), hasLength(2));
    });
  });
}
