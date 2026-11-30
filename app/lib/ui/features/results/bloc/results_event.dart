part of 'results_bloc.dart';

sealed class ResultsEvent extends Equatable {
  const ResultsEvent();
}

final class ResultsRequested extends ResultsEvent {
  const ResultsRequested(this.day);

  final String day;

  @override
  List<Object> get props => [day];
}
