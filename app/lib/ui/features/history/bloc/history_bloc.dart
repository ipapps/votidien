import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/data/repositories/results_repository.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/results.dart';

part 'history_event.dart';
part 'history_state.dart';

class HistoryBloc extends Bloc<HistoryEvent, HistoryState> {
  HistoryBloc({
    required this._resultsRepository,
    required this._candidateRepository,
  }) : super(const HistoryLoading()) {
    on<HistoryRequested>(_onRequested);
  }

  final ResultsRepository _resultsRepository;
  final CandidateRepository _candidateRepository;

  Future<void> _onRequested(
    HistoryRequested event,
    Emitter<HistoryState> emit,
  ) async {
    emit(const HistoryLoading());
    try {
      final days = await _resultsRepository.getHistory();
      final candidates = await _candidateRepository.getCandidatesById();
      emit(HistoryLoaded(days: days, candidates: candidates));
    } on Exception {
      emit(const HistoryFailure());
    }
  }
}
