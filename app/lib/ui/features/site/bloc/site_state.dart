part of 'site_bloc.dart';

sealed class SiteState extends Equatable {
  const SiteState();

  @override
  List<Object?> get props => [];
}

final class SiteLoading extends SiteState {
  const SiteLoading();
}

final class SiteFailure extends SiteState {
  const SiteFailure({this.nextRefresh});

  /// When the files are read again.
  final DateTime? nextRefresh;

  @override
  List<Object?> get props => [nextRefresh];
}

/// The files changed shape: the page has to load the new site.
final class SiteUpdateRequired extends SiteState {
  const SiteUpdateRequired();
}

/// What this page can do about the vote.
enum SiteVoting {
  /// The live view only reads, and never calls the voting server.
  none,
  open,

  /// The website does not vote for now. The app still does.
  closed,
}

final class SiteLoaded extends SiteState {
  const SiteLoaded({
    required this.today,
    required this.deadline,
    required this.live,
    required this.latest,
    required this.candidates,
    required this.history,
    this.voting = SiteVoting.none,
    this.myDay,
    this.myDayRead = false,
    this.ownVote = const OwnVote(),
    this.nextRefresh,
  });

  final Today today;

  /// When the open round closes, in the clock of this browser.
  final DateTime? deadline;
  final Live? live;

  /// The day of the last closure.
  final DayResult? latest;
  final Map<String, Candidate> candidates;

  /// The closed days, oldest first, for the replay of the first round.
  final List<DayResult> history;
  final SiteVoting voting;

  /// Null when nobody is signed in.
  final MyDay? myDay;

  /// Whether the voting server has answered for [today]. Until it has, it is
  /// asked again at each read.
  final bool myDayRead;

  /// The vote just made from here, which the count shows at once.
  final OwnVote ownVote;

  /// When the files are read again.
  final DateTime? nextRefresh;

  /// Whether the visitor still has a vote to cast here, now.
  bool get awaitsVote {
    final open = today.openRound;
    return open != null &&
        voting == SiteVoting.open &&
        !(myDay?.isDone(open.round) ?? false);
  }

  SiteLoaded copyWith({OwnVote? ownVote, DateTime? nextRefresh}) {
    return SiteLoaded(
      today: today,
      deadline: deadline,
      live: live,
      latest: latest,
      candidates: candidates,
      history: history,
      voting: voting,
      myDay: myDay,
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
    history,
    voting,
    myDay,
    myDayRead,
    ownVote,
    nextRefresh,
  ];
}
