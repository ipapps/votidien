part of 'trends_bloc.dart';

sealed class TrendsEvent extends Equatable {
  const TrendsEvent();

  @override
  List<Object> get props => [];
}

final class TrendsRequested extends TrendsEvent {
  const TrendsRequested();
}

final class TrendsMeasureSelected extends TrendsEvent {
  const TrendsMeasureSelected(this.measure);

  final FlowMeasure measure;

  @override
  List<Object> get props => [measure];
}
