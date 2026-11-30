part of 'candidates_bloc.dart';

sealed class CandidatesState extends Equatable {
  const CandidatesState();

  @override
  List<Object> get props => [];
}

final class CandidatesLoading extends CandidatesState {
  const CandidatesLoading();
}

final class CandidatesFailure extends CandidatesState {
  const CandidatesFailure();
}

final class CandidatesLoaded extends CandidatesState {
  const CandidatesLoaded(this.candidates);

  /// In the order of a directory, by family name.
  final List<Candidate> candidates;

  @override
  List<Object> get props => [candidates];
}
