part of 'home_bloc.dart';

sealed class HomeState extends Equatable {
  const HomeState();

  @override
  List<Object?> get props => [];
}

final class HomeLoading extends HomeState {
  const HomeLoading();
}

final class HomeFailure extends HomeState {
  const HomeFailure();
}

final class HomeUpdateRequired extends HomeState {
  const HomeUpdateRequired();
}

final class HomeLoaded extends HomeState {
  const HomeLoaded({
    required this.today,
    required this.deadline,
    required this.live,
    required this.latest,
    required this.candidates,
    required this.myDay,
    this.history = const [],
    this.closing = false,
  });

  final Today today;

  /// When the open round closes, in the clock of this phone.
  final DateTime? deadline;
  final Live? live;

  /// The day of the last closure.
  final DayResult? latest;
  final Map<String, Candidate> candidates;

  /// Null without a session.
  final MyDay? myDay;

  /// The closed days, oldest first, for the replay of the first round.
  final List<DayResult> history;

  /// The open round has reached its closing, and its results are still on
  /// their way: the screen says the count is under way.
  final bool closing;

  HomeLoaded closingNow() {
    return HomeLoaded(
      today: today,
      deadline: deadline,
      live: live,
      latest: latest,
      candidates: candidates,
      myDay: myDay,
      history: history,
      closing: true,
    );
  }

  @override
  List<Object?> get props => [
    today,
    deadline,
    live,
    latest,
    candidates,
    myDay,
    history,
    closing,
  ];
}
