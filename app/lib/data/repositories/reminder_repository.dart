import 'dart:math';

import 'package:votidien/data/services/reminder_service.dart';
import 'package:votidien/data/services/secure_store.dart';
import 'package:votidien/domain/models/reminder.dart';

const _enabledKey = 'reminders_enabled';
const _enabled = 'yes';
const _renewalEndKey = 'renewal_end';

/// A vote may reach the server over these first five minutes.
const _openingSpreadSeconds = 300;

/// A closing is published within seconds, so a result never rings too early.
const _resultDelaySeconds = 20;
const _resultSpreadSeconds = 60;

/// The server lists the reminders of seven days, today included.
const _listedDays = 7;

class ReminderRepository {
  ReminderRepository({
    required this._service,
    required this._store,
    required this._now,
    required this._random,
  });

  final ReminderService _service;
  final SecureStore _store;
  final DateTime Function() _now;
  final Random _random;

  /// Null until today's file is read for the first time.
  List<Reminder>? _latest;

  /// The last programming asked for.
  Future<void> _programming = Future<void>.value();

  /// Reminders stay off until the person asks for them. They are a
  /// convenience: no failure here may ever break a screen or a vote.
  Future<bool> isEnabled() async {
    try {
      return await _store.read(_enabledKey) == _enabled;
    } on Exception {
      return false;
    }
  }

  /// Takes the list of today's file, whose day is [day]. The same list changes
  /// nothing, since the file is read every half minute.
  Future<void> sync(List<Reminder> reminders, {required String day}) async {
    final listed = _withLast(reminders, day);
    if (_sameAsLatest(listed)) return;
    _latest = listed;
    try {
      if (await isEnabled() || await _renewalEnd() != null) {
        await _program();
      }
    } on Exception {
      return;
    }
  }

  /// The first reminder of the seventh day says that the reminders stop that
  /// evening. A list that ends sooner, at the silence or after the election,
  /// says nothing: opening the app would bring no other reminder.
  List<Reminder> _withLast(List<Reminder> reminders, String day) {
    final today = DateTime.parse(day);
    // Midnight in UTC falls after the last closing in Paris of the day before,
    // and before the first opening of the day.
    final lastDay = DateTime.utc(
      today.year,
      today.month,
      today.day + _listedDays - 1,
    );
    Reminder? first;
    for (final reminder in reminders) {
      if (reminder.at.isBefore(lastDay)) continue;
      if (first == null || reminder.at.isBefore(first.at)) first = reminder;
    }
    return [
      for (final reminder in reminders)
        if (identical(reminder, first))
          Reminder(at: reminder.at, kind: reminder.kind, last: true)
        else
          reminder,
    ];
  }

  bool _sameAsLatest(List<Reminder> reminders) {
    final latest = _latest;
    if (latest == null || reminders.length != latest.length) return false;
    for (final (index, reminder) in reminders.indexed) {
      if (reminder != latest[index]) return false;
    }
    return true;
  }

  /// Returns false if the person refuses the question of the system.
  Future<bool> enable() async {
    try {
      if (!await _service.requestPermission()) return false;
      await _store.write(_enabledKey, _enabled);
      await _program();
      return true;
    } on Exception {
      return false;
    }
  }

  /// Asks once for the right to ring at the end of a renewal, which does not
  /// turn the daily reminders on.
  Future<void> askForRenewalEnd() async {
    try {
      await _service.requestPermission();
    } on Exception {
      return;
    }
  }

  /// Takes the end of the renewal, or null without one. It stays stored so
  /// that it rings without another opening: a person who renews their vote
  /// may never come back to learn that it stopped.
  Future<void> syncRenewal(DateTime? endsAt) async {
    try {
      final next = endsAt?.toUtc().toIso8601String();
      if (await _store.read(_renewalEndKey) == next) return;
      if (next == null) {
        await _store.delete(_renewalEndKey);
      } else {
        await _store.write(_renewalEndKey, next);
      }
      await _program();
    } on Exception {
      return;
    }
  }

  Future<void> disable() async {
    try {
      await _store.delete(_enabledKey);
      await _program();
    } on Exception {
      return;
    }
  }

  /// Three screens program the reminders. Each programming waits for the one
  /// before it, so that an older list never lands after a newer one.
  Future<void> _program() {
    final next = _programming.then((_) => _programNow());
    _programming = next.catchError((Object _) {});
    return next;
  }

  /// Each phone draws its own delay, so they do not all open at once.
  Future<void> _programNow() async {
    final now = _now();
    final daily = await isEnabled() ? _latest : null;
    final renewalEnd = await _renewalEnd();
    final coming = [
      for (final reminder in [...?daily, ?renewalEnd])
        Reminder(
          at: reminder.at.add(_delayOf(reminder)),
          kind: reminder.kind,
          last: reminder.last,
        ),
    ].where((reminder) => reminder.at.isAfter(now)).toList();
    await _service.replaceAll(coming);
  }

  Future<Reminder?> _renewalEnd() async {
    final stored = await _store.read(_renewalEndKey);
    return stored == null
        ? null
        : Reminder(
            at: DateTime.parse(stored),
            kind: ReminderKind.renewalEnded,
          );
  }

  Duration _delayOf(Reminder reminder) {
    final seconds = reminder.kind.opensAVote
        ? _random.nextInt(_openingSpreadSeconds)
        : _resultDelaySeconds + _random.nextInt(_resultSpreadSeconds);
    return Duration(seconds: seconds);
  }
}
