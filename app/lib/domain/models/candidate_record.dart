import 'package:equatable/equatable.dart';
import 'package:votidien/domain/models/shifts.dart';

/// A candidate's place in one closed first round.
class RoundPlace extends Equatable {
  const RoundPlace({
    required this.day,
    required this.shareTenths,
    required this.rank,
    required this.voters,
  });

  final String day;

  /// The share of the votes for a candidate, as the real election counts it.
  final int shareTenths;

  /// Null on a day nobody chose them.
  final int? rank;

  /// Every voter of that round, the blank ones included.
  final int voters;

  @override
  List<Object?> get props => [day, shareTenths, rank, voters];
}

/// What Votidien knows of one candidate, from the files already published.
class CandidateRecord extends Equatable {
  const CandidateRecord({
    required this.latest,
    required this.evenings,
    required this.shares,
    required this.duels,
    required this.duelEvenings,
    required this.wins,
    required this.flowsDay,
    required this.stayed,
    required this.departures,
    required this.arrivals,
    required this.loyalty,
  });

  /// The last closed first round, null before any.
  final RoundPlace? latest;

  /// The days of the last fourteen first rounds, oldest first.
  final List<String> evenings;

  /// Their share at each of those evenings, in tenths.
  final List<int> shares;

  /// The evenings they reached the duel, out of the evenings with a duel.
  final int duels;
  final int duelEvenings;

  /// The evenings they won.
  final int wins;

  /// The day the flows end on, null before any.
  final String? flowsDay;

  /// Their voters who chose them again, null when none did.
  final VoterFlow? stayed;

  /// Their voters gone to another candidate, the most first.
  final List<VoterFlow> departures;

  /// The voters come to them from another candidate.
  final int arrivals;

  final Loyalty? loyalty;

  /// Every voter the flows start from: their voters of the previous vote.
  int get leaving => departures.fold(
    stayed?.voters ?? 0,
    (sum, flow) => sum + flow.voters,
  );

  @override
  List<Object?> get props => [
    latest,
    evenings,
    shares,
    duels,
    duelEvenings,
    wins,
    flowsDay,
    stayed,
    departures,
    arrivals,
    loyalty,
  ];
}
