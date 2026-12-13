import 'dart:async';
import 'dart:math';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/data/repositories/results_repository.dart';
import 'package:votidien/data/repositories/today_repository.dart';
import 'package:votidien/data/repositories/vote_repository.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/domain/models/today.dart';
import 'package:votidien/domain/use_cases/count_own_vote.dart';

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

/// The home screen of the app, for a browser. It keeps the rhythm of the home
/// screen. The live view only reads the public files; the voting page also
/// asks the voting server what its visitor has done today.
class SiteBloc extends Bloc<SiteEvent, SiteState> {
  SiteBloc({
    required this._todayRepository,
    required this._resultsRepository,
    required this._candidateRepository,
    required Stream<void> ticks,
    required this._now,
    required this._random,
    this._voteRepository,
  }) : _voting = _voteRepository == null ? SiteVoting.none : SiteVoting.open,
       super(const SiteLoading()) {
    on<SiteRefreshed>(_onRefreshed);
    on<SiteBallotOpened>(_onBallotOpened);
    on<SiteTicked>(_onTicked);
    _ticks = ticks.listen((_) => add(const SiteTicked()));
  }

  final TodayRepository _todayRepository;
  final ResultsRepository _resultsRepository;
  final CandidateRepository _candidateRepository;
  final DateTime Function() _now;
  final Random _random;

  /// Null for the live view, which does not vote.
  final BallotRepository? _voteRepository;
  late final StreamSubscription<void> _ticks;

  DateTime? _nextRefresh;
  Closure? _knownClosure;
  DayResult? _latest;
  List<DayResult> _history = const [];
  SiteVoting _voting;
  MyDay? _myDay;
  String? _myDayRead;
  final _countOwnVote = CountOwnVote();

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
    _myDayRead = null;
    await _load(emit);
  }

  void _onBallotOpened(SiteBallotOpened event, Emitter<SiteState> emit) {
    if (state case SiteLoaded(:final today, :final live)) {
      _countOwnVote.openBallot(today.day, live);
    }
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
      final round = today.openRound?.round;
      final countedBefore =
          round != null && (_myDay?.mayBeCounted(round) ?? false);
      final fetched = round == null ? null : await _todayRepository.getLive();
      await _readMyDay(today);
      final live = _countOwnVote(
        fetched,
        today.day,
        // A vote of the website starts no renewal: one that runs now was
        // already counted, even if it only shows since the sign-in.
        countedBefore: countedBefore || (_myDay?.renewing ?? false),
        votedNow: _hasVoted(round),
      );
      final deadline = today.deadline(readAt);
      emit(
        SiteLoaded(
          today: today,
          deadline: deadline,
          live: live,
          latest: latest,
          candidates: candidates,
          history: _history,
          voting: _voting,
          myDay: _myDay,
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

  bool _hasVoted(int? round) =>
      round != null && (_myDay?.hasVoted(round) ?? false);

  /// Read once a day and each time the page comes back, as in the app. When
  /// the server does not answer, the page keeps what it knew.
  Future<void> _readMyDay(Today today) async {
    final votes = _voteRepository;
    if (votes == null || today.openRound == null) return;
    if (today.day == _myDayRead) return;
    try {
      _myDay = await votes.getMyDay();
      _voting = SiteVoting.open;
    } on WebVoteClosed {
      _myDay = null;
      _voting = SiteVoting.closed;
    } on VoteUnavailable {
      return;
    }
    _myDayRead = today.day;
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
