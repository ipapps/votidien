import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/today.dart';

import '../../helpers/fixtures.dart';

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
}
