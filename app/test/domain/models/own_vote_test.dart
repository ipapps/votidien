import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/own_vote.dart';
import 'package:votidien/domain/models/today.dart';

import '../../helpers/equality.dart';

void main() {
  const day = '2027-01-12';

  Live live(int voters, {int round = 1}) => Live(round: round, voters: voters);

  late OwnVote vote;

  /// Reads [fetched] as the bloc does, and keeps what the vote became.
  Live? read(
    Live? fetched, {
    String on = day,
    bool countedBefore = false,
    bool votedNow = false,
  }) {
    vote = vote.take(
      fetched,
      on,
      countedBefore: countedBefore,
      votedNow: votedNow,
    );
    return vote.onto(fetched, on);
  }

  setUp(() => vote = const OwnVote());

  test('a vote just made counts until the server catches up', () {
    vote = vote.openBallot(day, live(12));

    expect(read(live(12), votedNow: true), live(13));
    expect(read(live(12), countedBefore: true, votedNow: true), live(13));
    expect(read(live(15), countedBefore: true, votedNow: true), live(15));
  });

  test('a server that caught up behind the ballot already counts it', () {
    vote = vote.openBallot(day, live(12));

    expect(read(live(13)), live(13));
    expect(read(live(13), votedNow: true), live(13));
  });

  test('a vote found at the opening is already counted', () {
    expect(read(live(12), votedNow: true), live(12));
  });

  test('a renewal was counted before its owner votes', () {
    vote = vote.openBallot(day, live(12));

    expect(read(live(12), countedBefore: true, votedNow: true), live(12));
  });

  test('a ballot left without a vote adds nothing', () {
    vote = vote.openBallot(day, live(12));

    expect(read(live(12)), live(12));
  });

  test('a ballot opened on no count adds nothing', () {
    vote = vote.openBallot(day, null);

    expect(read(live(12), votedNow: true), live(12));
  });

  test('a ballot opened in another round adds nothing', () {
    vote = vote.openBallot(day, live(12));

    expect(read(live(3, round: 2), votedNow: true), live(3, round: 2));
  });

  test('a ballot opened the day before adds nothing', () {
    vote = vote.openBallot(day, live(12));

    expect(read(live(0), on: '2027-01-13', votedNow: true), live(0));
  });

  test('it only counts in its own round of its own day', () {
    vote = vote.openBallot(day, live(12));
    read(live(12), votedNow: true);

    expect(read(live(0, round: 2)), live(0, round: 2));
    expect(read(live(0), on: '2027-01-13'), live(0));
  });

  test('a new ballot keeps the vote already counted', () {
    vote = vote.openBallot(day, live(12));
    read(live(12), votedNow: true);
    vote = vote.openBallot(day, live(13));

    expect(read(live(12), countedBefore: true, votedNow: true), live(13));
  });

  test('nothing is counted while no round is open', () {
    vote = vote.openBallot(day, live(12));

    expect(read(null, votedNow: true), isNull);
    expect(vote, const OwnVote(atBallot: (day, 1, 12)));
  });

  test('each field tells two values apart', () {
    expectEachFieldCounts(const OwnVote(atBallot: (day, 1, 12)), const [
      OwnVote(),
      OwnVote(atBallot: (day, 1, 12), counted: (day, 1, 13)),
    ]);
  });
}
