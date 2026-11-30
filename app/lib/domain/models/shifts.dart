import 'package:equatable/equatable.dart';

/// Voters who moved from one candidate to another. The number of voters
/// always comes with the share, so a small group never looks like a movement.
class VoterFlow extends Equatable {
  const VoterFlow({
    required this.fromId,
    required this.toId,
    required this.voters,
    required this.shareTenths,
  });

  final String fromId;
  final String toId;
  final int voters;
  final int shareTenths;

  @override
  List<Object> get props => [fromId, toId, voters, shareTenths];
}

class Loyalty extends Equatable {
  const Loyalty({
    required this.candidateId,
    required this.loyal,
    required this.voters,
    required this.shareTenths,
  });

  final String candidateId;
  final int loyal;
  final int voters;
  final int shareTenths;

  @override
  List<Object> get props => [candidateId, loyal, voters, shareTenths];
}

/// The four global measures. There is never an individual journey here.
class Shifts extends Equatable {
  const Shifts({
    required this.day,
    required this.daily,
    required this.transfers,
    required this.loyalty,
  });

  final String? day;
  final List<VoterFlow> daily;
  final List<VoterFlow> transfers;
  final List<Loyalty> loyalty;

  @override
  List<Object?> get props => [day, daily, transfers, loyalty];
}
