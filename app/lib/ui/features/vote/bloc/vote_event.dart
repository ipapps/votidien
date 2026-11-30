part of 'vote_bloc.dart';

sealed class VoteEvent extends Equatable {
  const VoteEvent();

  @override
  List<Object> get props => [];
}

final class VoteStarted extends VoteEvent {
  const VoteStarted();
}

final class VoteCandidatePicked extends VoteEvent {
  const VoteCandidatePicked(this.candidateId);

  final String candidateId;

  @override
  List<Object> get props => [candidateId];
}

/// A tap on the blank vote: it picks it, or lets it go if it was picked.
final class VoteBlankPicked extends VoteEvent {
  const VoteBlankPicked();
}

final class VoteRenewalChanged extends VoteEvent {
  const VoteRenewalChanged({required this.renew});

  final bool renew;

  @override
  List<Object> get props => [renew];
}

final class VoteSubmitted extends VoteEvent {
  const VoteSubmitted();
}

/// The person accepted the offer of the blue screen.
final class VoteRemindersRequested extends VoteEvent {
  const VoteRemindersRequested();
}

/// The sign-in screen closed.
final class VoteSignInFinished extends VoteEvent {
  const VoteSignInFinished({required this.signedIn});

  final bool signedIn;

  @override
  List<Object> get props => [signedIn];
}
