import 'dart:async';
import 'dart:math';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/data/repositories/results_repository.dart';
import 'package:votidien/data/repositories/today_repository.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/domain/models/today.dart';

part 'site_event.dart';
part 'site_state.dart';

/// The rhythm of the participation file, published every 30 seconds.
const _refreshSeconds = 30;

/// Spreads the browsers out, so that they do not all arrive in the same second.
const _refreshSpread = 10;

/// A closing is visible about 7 seconds later: 2 to publish, 5 of cache.
const _closingDelaySeconds = 8;
const _closingSpread = 7;

/// While a closing is awaited, the page looks again this often.
const _waitingSeconds = 5;
const _waitingSpread = 5;

/// The home screen of the app, read only: the public files and nothing else.
/// It keeps the rhythm of the home screen.
class SiteBloc extends Bloc<SiteEvent, SiteState> {
  SiteBloc({
    required this._todayRepository,
    required this._resultsRepository,
    required this._candidateRepository,
    required Stream<void> ticks,
    required this._now,
    required this._random,
  }) : super(const SiteLoading()) {
    on<SiteRefreshed>(_onRefreshed);
    on<SiteTicked>(_onTicked);
    _ticks = ticks.listen((_) => add(const SiteTicked()));
  }

  final TodayRepository _todayRepository;
  final ResultsRepository _resultsRepository;
  final CandidateRepository _candidateRepository;
  final DateTime Function() _now;
  final Random _random;
  late final StreamSubscription<void> _ticks;

  DateTime? _nextRefresh;
  Closure? _knownClosure;
  DayResult? _latest;
  List<DayResult> _history = const [];

  @override
  Future<void> close() async {
    await _ticks.cancel();
    return super.close();
  }

  Future<void> _onRefreshed(
    SiteRefreshed event,
    Emitter<SiteState> emit,
  ) async {
    if (state is! SiteLoaded) emit(const SiteLoading());
    await _load(emit);
  }

  Future<void> _onTicked(SiteTicked event, Emitter<SiteState> emit) async {
    final next = _nextRefresh;
    if (next == null || _now().isBefore(next)) return;
    _nextRefresh = null;
    await _load(emit);
  }

  Future<void> _load(Emitter<SiteState> emit) async {
    try {
      final today = await _todayRepository.getToday();
      final readAt = _now();
      final candidates = await _candidateRepository.getCandidatesById();
      final latest = await _latestResult(today.lastClosure);
      final live = today.openRound == null
          ? null
          : await _todayRepository.getLive();
      final deadline = today.deadline(readAt);
      emit(
        SiteLoaded(
          today: today,
          deadline: deadline,
          live: live,
          latest: latest,
          candidates: candidates,
          history: _history,
        ),
      );
      _planNextRefresh(today, deadline);
    } on UpdateRequired {
      emit(const SiteUpdateRequired());
    } on ContentUnavailable {
      if (state is! SiteLoaded) emit(const SiteFailure());
      _nextRefresh = _inSeconds(_refreshSeconds, _refreshSpread);
    }
  }

  /// Reads the history only when a round has closed. The history can be a few
  /// seconds older than `today.json`, so a closure only counts as known once
  /// the file really holds its round.
  Future<DayResult?> _latestResult(Closure? closure) async {
    if (closure == null) return null;
    if (closure == _knownClosure) return _latest;

    final history = await _resultsRepository.getHistory();
    final latest = history.where((day) => day.day == closure.day).firstOrNull;
    _latest = latest ?? _latest;
    _history = history;
    if (latest?.roundNumber(closure.round) != null) _knownClosure = closure;
    return _latest;
  }

  void _planNextRefresh(Today today, DateTime? deadline) {
    final now = _now();
    final closure = today.lastClosure;
    final waiting =
        (deadline != null && !deadline.isAfter(now)) ||
        (closure != null && closure != _knownClosure);
    if (waiting) {
      _nextRefresh = _inSeconds(_waitingSeconds, _waitingSpread);
      return;
    }

    final regular = _inSeconds(_refreshSeconds, _refreshSpread);
    if (deadline == null || deadline.isAfter(regular)) {
      _nextRefresh = regular;
    } else {
      final delay = _closingDelaySeconds + _random.nextInt(_closingSpread);
      _nextRefresh = deadline.add(Duration(seconds: delay));
    }
  }

  DateTime _inSeconds(int seconds, int spread) {
    final delay = seconds + _random.nextInt(spread);
    return _now().add(Duration(seconds: delay));
  }
}
