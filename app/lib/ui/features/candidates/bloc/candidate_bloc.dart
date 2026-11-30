import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/data/repositories/results_repository.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/candidate_record.dart';
import 'package:votidien/domain/use_cases/compute_candidate_record.dart';

part 'candidate_event.dart';
part 'candidate_state.dart';

/// The sheet of one candidate: who they are, and what Votidien knows of them,
/// from the files already published.
class CandidateBloc extends Bloc<CandidateEvent, CandidateState> {
  CandidateBloc({
    required this._candidateId,
    required this._resultsRepository,
    required this._candidateRepository,
  }) : super(const CandidateLoading()) {
    on<CandidateRequested>(_onRequested);
  }

  final String _candidateId;
  final ResultsRepository _resultsRepository;
  final CandidateRepository _candidateRepository;

  Future<void> _onRequested(
    CandidateRequested event,
    Emitter<CandidateState> emit,
  ) async {
    final shown = state;
    if (shown is! CandidateLoaded) emit(const CandidateLoading());
    try {
      final candidates = await _candidateRepository.getCandidatesById();
      final candidate = candidates[_candidateId];
      if (candidate == null) {
        emit(const CandidateMissing());
        return;
      }
      final days = await _resultsRepository.getHistory();
      final shifts = await _resultsRepository.getShifts();
      emit(
        CandidateLoaded(
          candidate: candidate,
          record: computeCandidateRecord(
            _candidateId,
            days,
            shifts,
            candidates,
          ),
          candidates: candidates,
        ),
      );
    } on Exception {
      if (shown is! CandidateLoaded) emit(const CandidateFailure());
    }
  }
}
