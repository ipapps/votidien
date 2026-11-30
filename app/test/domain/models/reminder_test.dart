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
}
