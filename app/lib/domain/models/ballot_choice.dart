import 'package:equatable/equatable.dart';

/// What a voter picks: a candidate, or a blank vote, which counts among the
/// voters but for nobody.
sealed class BallotChoice extends Equatable {
  const BallotChoice();

  /// As the server writes it: a blank vote names nobody.
  String? get candidateIdOrNull => switch (this) {
    CandidateChoice(:final candidateId) => candidateId,
    BlankChoice() => null,
  };
}

final class CandidateChoice extends BallotChoice {
  const CandidateChoice(this.candidateId);

  final String candidateId;

  @override
  List<Object> get props => [candidateId];
}

final class BlankChoice extends BallotChoice {
  const BlankChoice();

  @override
  List<Object> get props => [];
}
