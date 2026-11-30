part of 'candidates_bloc.dart';

sealed class CandidatesEvent extends Equatable {
  const CandidatesEvent();

  @override
  List<Object> get props => [];
}

final class CandidatesRequested extends CandidatesEvent {
  const CandidatesRequested();
}
