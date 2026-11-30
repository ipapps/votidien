import 'package:votidien/domain/models/results.dart';

List<T> _list<T>(
  List<dynamic> items,
  T Function(Map<String, dynamic>) convert,
) {
  return items.cast<Map<String, dynamic>>().map(convert).toList();
}

Place _place(Map<String, dynamic> json) {
  return switch (json) {
    {
      'candidate': final String candidate,
      'votes': final int votes,
      'share_tenths': final int shareTenths,
    } =>
      Place(candidateId: candidate, votes: votes, shareTenths: shareTenths),
    _ => throw const FormatException('place'),
  };
}

RoundResult _round(Map<String, dynamic> json) {
  return switch (json) {
    {
      'round': final int round,
      'direct_votes': final int directVotes,
      'renewed_votes': final int renewedVotes,
      'ranking': final List<dynamic> ranking,
    } =>
      RoundResult(
        round: round,
        voters: directVotes + renewedVotes,
        ranking: _list(ranking, _place),
        blankVotes: _blank(json['blank_votes']),
      ),
    _ => throw const FormatException('round'),
  };
}

class DayResultApiModel {
  const DayResultApiModel(this.result);

  factory DayResultApiModel.fromJson(Map<String, dynamic> json) {
    return switch (json) {
      {
        'day': final String day,
        'winner': final String? winner,
        'rounds': final List<dynamic> rounds,
      } =>
        DayResultApiModel(
          DayResult(day: day, winnerId: winner, rounds: _list(rounds, _round)),
        ),
      _ => throw const FormatException('day'),
    };
  }

  final DayResult result;
}

/// Files written before the blank vote have no such field: none was cast.
int _blank(Object? blank) {
  return switch (blank) {
    null => 0,
    final int count => count,
    _ => throw const FormatException('blank'),
  };
}

int _count(Object? votes) {
  return switch (votes) {
    final int count => count,
    _ => throw const FormatException('votes'),
  };
}

RoundVotes _roundVotes(Map<String, dynamic> json) {
  return switch (json) {
    {'round': final int round, 'votes': final Map<String, dynamic> votes} =>
      RoundVotes(
        round: round,
        votes: votes.map(
          (candidate, count) => MapEntry(candidate, _count(count)),
        ),
        blank: _blank(json['blank']),
      ),
    _ => throw const FormatException('round votes'),
  };
}

class DayVotesApiModel {
  const DayVotesApiModel(this.votes);

  factory DayVotesApiModel.fromJson(Map<String, dynamic> json) {
    return switch (json) {
      {'day': final String day, 'rounds': final List<dynamic> rounds} =>
        DayVotesApiModel(
          DayVotes(day: day, rounds: _list(rounds, _roundVotes)),
        ),
      _ => throw const FormatException('day votes'),
    };
  }

  final DayVotes votes;
}
