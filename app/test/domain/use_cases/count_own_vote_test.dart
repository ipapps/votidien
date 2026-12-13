import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/today.dart';
import 'package:votidien/domain/use_cases/count_own_vote.dart';

void main() {
  const day = '2027-01-12';

  Live live(int voters, {int round = 1}) => Live(round: round, voters: voters);

  test('a vote just made counts until the server catches up', () {
    final count = CountOwnVote();

    expect(
      count(
        live(12),
        day,
        countedBefore: false,
        votedNow: true,
        shownBefore: 12,
      ),
      live(13),
    );
    expect(
      count(
        live(12),
        day,
        countedBefore: true,
        votedNow: true,
        shownBefore: 13,
      ),
      live(13),
    );
    expect(
      count(
        live(15),
        day,
        countedBefore: true,
        votedNow: true,
        shownBefore: 13,
      ),
      live(15),
    );
  });

  test('a vote found at the opening is already counted', () {
    final count = CountOwnVote();

    expect(
      count(
        live(12),
        day,
        countedBefore: false,
        votedNow: true,
        shownBefore: null,
      ),
      live(12),
    );
  });

  test('it only counts in its own round of its own day', () {
    final count = CountOwnVote()
      ..call(
        live(12),
        day,
        countedBefore: false,
        votedNow: true,
        shownBefore: 12,
      );

    expect(
      count(
        live(0, round: 2),
        day,
        countedBefore: false,
        votedNow: false,
        shownBefore: null,
      ),
      live(0, round: 2),
    );
    expect(
      count(
        live(0),
        '2027-01-13',
        countedBefore: false,
        votedNow: false,
        shownBefore: null,
      ),
      live(0),
    );
  });

  test('nothing is counted while no round is open', () {
    final count = CountOwnVote();

    expect(
      count(
        null,
        day,
        countedBefore: false,
        votedNow: false,
        shownBefore: null,
      ),
      isNull,
    );
  });
}
