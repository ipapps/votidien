part of 'candidate_bloc.dart';

sealed class CandidateState extends Equatable {
  const CandidateState();

  @override
  List<Object> get props => [];
}

final class CandidateLoading extends CandidateState {
  const CandidateLoading();
}

final class CandidateFailure extends CandidateState {
  const CandidateFailure();
}

/// No candidate has this identifier, in an old link for instance.
final class CandidateMissing extends CandidateState {
  const CandidateMissing();
}

final class CandidateLoaded extends CandidateState {
  const CandidateLoaded({
    required this.candidate,
    required this.record,
    required this.candidates,
  });

  final Candidate candidate;
  final CandidateRecord record;

  /// Every candidate, for the names of the flows and the colours.
  final Map<String, Candidate> candidates;

  @override
  List<Object> get props => [candidate, record, candidates];
}
