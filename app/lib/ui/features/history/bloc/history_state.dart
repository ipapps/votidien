part of 'history_bloc.dart';

sealed class HistoryState extends Equatable {
  const HistoryState();

  @override
  List<Object> get props => [];
}

final class HistoryLoading extends HistoryState {
  const HistoryLoading();
}

final class HistoryFailure extends HistoryState {
  const HistoryFailure();
}

final class HistoryLoaded extends HistoryState {
  const HistoryLoaded({required this.days, required this.candidates});

  /// From the oldest to the latest.
  final List<DayResult> days;
  final Map<String, Candidate> candidates;

  @override
  List<Object> get props => [days, candidates];
}
