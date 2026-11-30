part of 'home_bloc.dart';

sealed class HomeEvent extends Equatable {
  const HomeEvent();

  @override
  List<Object> get props => [];
}

/// The screen opened, the person retried, or the app came back.
final class HomeRefreshed extends HomeEvent {
  const HomeRefreshed();
}

/// One second went by.
final class HomeTicked extends HomeEvent {
  const HomeTicked();
}
