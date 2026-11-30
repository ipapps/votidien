part of 'candidate_bloc.dart';

sealed class CandidateEvent extends Equatable {
  const CandidateEvent();

  @override
  List<Object> get props => [];
}

final class CandidateRequested extends CandidateEvent {
  const CandidateRequested();
}
