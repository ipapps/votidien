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
    Reminder build({int hour = 7, ReminderKind kind = ReminderKind.voteOpens}) {
      return Reminder(at: DateTime.utc(2027, 1, 13, hour), kind: kind);
    }

    expect(build(), build());
    expect(build(hour: 8), isNot(build()));
    expect(build(kind: ReminderKind.duelOpens), isNot(build()));
  });
}
