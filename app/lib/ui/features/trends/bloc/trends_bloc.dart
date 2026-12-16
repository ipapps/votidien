import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/data/repositories/results_repository.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/trends.dart';
import 'package:votidien/domain/use_cases/compute_trends.dart';

part 'trends_event.dart';
part 'trends_state.dart';

class TrendsBloc extends Bloc<TrendsEvent, TrendsState> {
  TrendsBloc({
    required this._resultsRepository,
    required this._candidateRepository,
  }) : super(const TrendsLoading()) {
    on<TrendsRequested>(_onRequested);
    on<TrendsMeasureSelected>(_onMeasureSelected);
  }

  final ResultsRepository _resultsRepository;
  final CandidateRepository _candidateRepository;

  Future<void> _onRequested(
    TrendsRequested event,
    Emitter<TrendsState> emit,
  ) async {
    // Coming back to the tab refreshes it in place: no loading screen, and the
    // measure picked stays.
    final shown = state;
    if (shown is! TrendsLoaded) emit(const TrendsLoading());
    try {
      final days = await _resultsRepository.getHistory();
      final shifts = await _resultsRepository.getShifts();
      final candidates = await _candidateRepository.getCandidatesById();
      emit(
        TrendsLoaded(
          trends: computeTrends(days, shifts, candidates),
          candidates: candidates,
          // Read after the wait: a measure picked meanwhile stays.
          measure: switch (state) {
            TrendsLoaded(:final measure) => measure,
            _ => FlowMeasure.daily,
          },
        ),
      );
    } on Exception {
      if (shown is! TrendsLoaded) emit(const TrendsFailure());
    }
  }

  void _onMeasureSelected(
    TrendsMeasureSelected event,
    Emitter<TrendsState> emit,
  ) {
    if (state case final TrendsLoaded loaded) {
      emit(
        TrendsLoaded(
          trends: loaded.trends,
          candidates: loaded.candidates,
          measure: event.measure,
        ),
      );
    }
  }
}
