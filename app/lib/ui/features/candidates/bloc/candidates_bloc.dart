import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/use_cases/alphabetical.dart';

part 'candidates_event.dart';
part 'candidates_state.dart';

/// The candidates still in the race, as a directory lists them.
class CandidatesBloc extends Bloc<CandidatesEvent, CandidatesState> {
  CandidatesBloc({required this._candidateRepository})
    : super(const CandidatesLoading()) {
    on<CandidatesRequested>(_onRequested);
  }

  final CandidateRepository _candidateRepository;

  Future<void> _onRequested(
    CandidatesRequested event,
    Emitter<CandidatesState> emit,
  ) async {
    // Coming back to the tab refreshes it in place, without a loading screen.
    final shown = state;
    if (shown is! CandidatesLoaded) emit(const CandidatesLoading());
    try {
      final candidates = await _candidateRepository.getCandidates();
      emit(
        CandidatesLoaded(
          alphabetical(candidates.where((candidate) => candidate.active)),
        ),
      );
    } on Exception {
      if (shown is! CandidatesLoaded) emit(const CandidatesFailure());
    }
  }
}
