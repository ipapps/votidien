part of 'vote_bloc.dart';

sealed class VoteState extends Equatable {
  const VoteState();

  @override
  List<Object?> get props => [];
}

final class VoteLoading extends VoteState {
  const VoteLoading();
}

final class VoteFailure extends VoteState {
  const VoteFailure();
}

/// No round is open: the hours just ended, or the vote is suspended.
final class VoteClosed extends VoteState {
  const VoteClosed();
}

/// The website does not vote for now. The app still does.
final class VoteWebClosed extends VoteState {
  const VoteWebClosed();
}

final class VoteAlreadyCast extends VoteState {
  const VoteAlreadyCast({
    required this.round,
    required this.closesAt,
    required this.choice,
    this.blank = false,
  });

  final int round;
  final String closesAt;

  /// Known only if the vote was made from this phone.
  final Candidate? choice;

  /// The vote made from this phone was blank.
  final bool blank;

  @override
  List<Object?> get props => [round, closesAt, choice, blank];
}

final class VoteBallot extends VoteState {
  const VoteBallot({
    required this.day,
    required this.round,
    required this.closesAt,
    required this.deadline,
    required this.candidates,
    this.lastChoice,
    this.pickedId,
    this.blankPicked = false,
    this.renew = false,
    this.renewalRunning = false,
    this.submitting = false,
    this.signInNeeded = false,
    this.problem = false,
  });

  final String day;
  final int round;
  final String closesAt;
  final DateTime? deadline;

  /// In a random order, drawn once for this opening.
  final List<Candidate> candidates;

  /// The last vote made on this phone, offered first on the ballot of the
  /// first round, and never picked in advance.
  final BallotChoice? lastChoice;
  final String? pickedId;

  /// A blank vote is picked instead of a candidate. Never both.
  final bool blankPicked;
  final bool renew;

  /// A renewal was already running when the ballot opened.
  final bool renewalRunning;

  /// The duel never changes a running renewal: voting only extends it, with
  /// its own candidate.
  bool get keepsRenewal => round == 2 && renewalRunning;

  final bool submitting;
  final bool signInNeeded;

  /// The last attempt failed for a reason the person can retry.
  final bool problem;

  /// The candidate of [lastChoice], at the top of the ballot.
  Candidate? get lastCandidate => switch (lastChoice) {
    CandidateChoice(:final candidateId) =>
      candidates.where((candidate) => candidate.id == candidateId).firstOrNull,
    _ => null,
  };

  /// What the vote would send, if anything is picked.
  BallotChoice? get choice {
    if (blankPicked) return const BlankChoice();
    return switch (pickedId) {
      final String id => CandidateChoice(id),
      null => null,
    };
  }

  /// [unpick] clears the candidate, which a null [pickedId] cannot say.
  VoteBallot copyWith({
    String? pickedId,
    bool unpick = false,
    bool? blankPicked,
    bool? renew,
    bool? submitting,
    bool? signInNeeded,
    bool? problem,
  }) {
    return VoteBallot(
      day: day,
      round: round,
      closesAt: closesAt,
      deadline: deadline,
      candidates: candidates,
      lastChoice: lastChoice,
      pickedId: unpick ? null : pickedId ?? this.pickedId,
      blankPicked: blankPicked ?? this.blankPicked,
      renew: renew ?? this.renew,
      renewalRunning: renewalRunning,
      submitting: submitting ?? this.submitting,
      signInNeeded: signInNeeded ?? this.signInNeeded,
      problem: problem ?? this.problem,
    );
  }

  @override
  List<Object?> get props => [
    day,
    round,
    closesAt,
    deadline,
    candidates,
    lastChoice,
    pickedId,
    blankPicked,
    renew,
    renewalRunning,
    submitting,
    signInNeeded,
    problem,
  ];
}

final class VoteDone extends VoteState {
  const VoteDone({
    required this.closesAt,
    required this.renewing,
    required this.offersReminders,
    this.extendsRenewal = false,
    this.ballotName,
  });

  final String closesAt;
  final bool renewing;

  /// The vote extended a running renewal, which keeps its candidate.
  final bool extendsRenewal;

  /// The right moment to offer them, and only if they are off.
  final bool offersReminders;

  /// The name on the ballot of the ceremony; none for a blank vote. It only
  /// lives on this screen, and is never stored.
  final String? ballotName;

  @override
  List<Object?> get props => [
    closesAt,
    renewing,
    extendsRenewal,
    offersReminders,
    ballotName,
  ];
}
