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
  const HomeFailure({this.nextRefresh});

  /// When the files are read again.
  final DateTime? nextRefresh;

  @override
  List<Object?> get props => [nextRefresh];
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
    this.myDayRead = false,
    this.ownVote = const OwnVote(),
    this.nextRefresh,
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

  /// Whether the voting server has answered for [today]. Until it has, it is
  /// asked again at each read.
  final bool myDayRead;

  /// The vote just made from here, which the count shows at once.
  final OwnVote ownVote;

  /// When the files are read again.
  final DateTime? nextRefresh;

  HomeLoaded copyWith({
    bool? closing,
    OwnVote? ownVote,
    DateTime? nextRefresh,
  }) {
    return HomeLoaded(
      today: today,
      deadline: deadline,
      live: live,
      latest: latest,
      candidates: candidates,
      myDay: myDay,
      history: history,
      closing: closing ?? this.closing,
      myDayRead: myDayRead,
      ownVote: ownVote ?? this.ownVote,
      nextRefresh: nextRefresh ?? this.nextRefresh,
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
    myDayRead,
    ownVote,
    nextRefresh,
  ];
}
