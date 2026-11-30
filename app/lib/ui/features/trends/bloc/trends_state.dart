part of 'trends_bloc.dart';

/// The three global measures of the shift, one at a time.
enum FlowMeasure { daily, transfers, loyalty }

sealed class TrendsState extends Equatable {
  const TrendsState();

  @override
  List<Object> get props => [];
}

final class TrendsLoading extends TrendsState {
  const TrendsLoading();
}

final class TrendsFailure extends TrendsState {
  const TrendsFailure();
}

final class TrendsLoaded extends TrendsState {
  const TrendsLoaded({
    required this.trends,
    required this.candidates,
    this.measure = FlowMeasure.daily,
  });

  final Trends trends;
  final Map<String, Candidate> candidates;
  final FlowMeasure measure;

  @override
  List<Object> get props => [trends, candidates, measure];
}
