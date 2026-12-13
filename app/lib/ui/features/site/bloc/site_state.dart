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
  const SiteFailure();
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

  /// Whether the visitor still has a vote to cast here, now.
  bool get awaitsVote {
    final open = today.openRound;
    return open != null &&
        voting == SiteVoting.open &&
        !(myDay?.isDone(open.round) ?? false);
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
  ];
}
