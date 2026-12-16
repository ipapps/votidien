part of 'home_bloc.dart';

sealed class HomeEvent extends Equatable {
  const HomeEvent();

  @override
  List<Object> get props => [];
}

/// What reads the files. One reading runs at a time, in order.
sealed class HomeReading extends HomeEvent {
  const HomeReading();
}

/// The screen opened, the person retried, or the app came back.
final class HomeRefreshed extends HomeReading {
  const HomeRefreshed();
}

/// The person leaves for the ballot. The screen stays behind it.
final class HomeBallotOpened extends HomeEvent {
  const HomeBallotOpened();
}

/// One second went by.
final class HomeTicked extends HomeEvent {
  const HomeTicked();
}

/// The reading planned has come.
final class _HomeReadingDue extends HomeReading {
  const _HomeReadingDue();
}
