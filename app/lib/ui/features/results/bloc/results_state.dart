part of 'results_bloc.dart';

sealed class ResultsState extends Equatable {
  const ResultsState();

  @override
  List<Object> get props => [];
}

final class ResultsLoading extends ResultsState {
  const ResultsLoading();
}

final class ResultsFailure extends ResultsState {
  const ResultsFailure();
}

final class ResultsLoaded extends ResultsState {
  const ResultsLoaded({required this.result, required this.candidates});

  final DayResult result;
  final Map<String, Candidate> candidates;

  @override
  List<Object> get props => [result, candidates];
}
