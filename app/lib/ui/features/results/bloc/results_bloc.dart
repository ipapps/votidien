import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/data/repositories/results_repository.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/domain/use_cases/rank_day.dart';

part 'results_event.dart';
part 'results_state.dart';

class ResultsBloc extends Bloc<ResultsEvent, ResultsState> {
  ResultsBloc({
    required this._resultsRepository,
    required this._candidateRepository,
  }) : super(const ResultsLoading()) {
    on<ResultsRequested>(_onRequested);
  }

  final ResultsRepository _resultsRepository;
  final CandidateRepository _candidateRepository;

  Future<void> _onRequested(
    ResultsRequested event,
    Emitter<ResultsState> emit,
  ) async {
    emit(const ResultsLoading());
    try {
      final votes = await _resultsRepository.getDay(event.day);
      final candidates = await _candidateRepository.getCandidatesById();
      emit(
        ResultsLoaded(
          result: rankDay(votes, candidates),
          candidates: candidates,
        ),
      );
    } on ContentUnavailable {
      emit(const ResultsFailure());
    }
  }
}
