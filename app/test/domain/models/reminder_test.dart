import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/reminder.dart';

void main() {
  test('only the openings reach the voting server', () {
    expect(ReminderKind.voteOpens.opensAVote, isTrue);
    expect(ReminderKind.duelOpens.opensAVote, isTrue);
    expect(ReminderKind.firstResults.opensAVote, isFalse);
    expect(ReminderKind.dayResults.opensAVote, isFalse);
    expect(ReminderKind.renewalEnded.opensAVote, isFalse);
  });

  test('the results say where to look, without a score', () {
    expect(
      ReminderKind.firstResults.body,
      'Le classement du jour vous attend.',
    );
    expect(ReminderKind.dayResults.body, 'Découvrez le duel du soir.');
  });

  test('no text names a candidate, a score or a poll result', () {
    for (final kind in ReminderKind.values) {
      expect('${kind.title} ${kind.body}', isNot(contains('%')));
      expect(kind.title, isNot(contains('sondage')));
    }
  });

  test('the time and the kind each tell two reminders apart', () {
    Reminder build({
      int hour = 7,
      ReminderKind kind = ReminderKind.voteOpens,
      bool last = false,
    }) {
      return Reminder(
        at: DateTime.utc(2027, 1, 13, hour),
        kind: kind,
        last: last,
      );
    }

    expect(build(), build());
    expect(build(hour: 8), isNot(build()));
    expect(build(kind: ReminderKind.duelOpens), isNot(build()));
    expect(build(last: true), isNot(build()));
  });

  test('a reminder says what its kind says', () {
    final plain = Reminder(
      at: DateTime.utc(2027, 1, 13, 7),
      kind: ReminderKind.duelOpens,
    );

    expect(plain.last, isFalse);
    expect(plain.title, 'Le vote est ouvert');
    expect(plain.body, 'Le duel du jour commence.');
  });

  test('the last one says that the reminders stop', () {
    final last = Reminder(
      at: DateTime.utc(2027, 1, 13, 7),
      kind: ReminderKind.voteOpens,
      last: true,
    );

    expect(last.title, 'Le vote est ouvert');
    expect(
      last.body,
      "Vous n'avez pas ouvert Votidien depuis 6 jours. "
      "Vos rappels s'arrêtent ce soir.",
    );
  });
}
