import 'dart:async';
import 'dart:math';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/data/repositories/reminder_repository.dart';
import 'package:votidien/data/repositories/results_repository.dart';
import 'package:votidien/data/repositories/today_repository.dart';
import 'package:votidien/data/repositories/vote_repository.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/domain/models/today.dart';

part 'home_event.dart';
part 'home_state.dart';

/// The rhythm of the participation file, published every 30 seconds.
const _refreshSeconds = 30;

/// Spreads the phones out, so that they do not all arrive in the same second.
const _refreshSpread = 10;

/// A closing is visible about 7 seconds later: 2 to publish, 5 of cache. The
/// evening is a meeting at a set time, so the spread stays short.
const _closingDelaySeconds = 7;
const _closingSpread = 4;

/// While a closing is awaited, the phone looks again this often: the screen
/// says the count is under way, so the wait must stay short.
const _waitingSeconds = 3;
const _waitingSpread = 3;

class HomeBloc extends Bloc<HomeEvent, HomeState> {
  HomeBloc({
    required this._todayRepository,
    required this._resultsRepository,
    required this._candidateRepository,
    required this._voteRepository,
    required this._reminderRepository,
    required Stream<void> ticks,
    required this._now,
    required this._random,
  }) : super(const HomeLoading()) {
    on<HomeRefreshed>(_onRefreshed);
    on<HomeTicked>(_onTicked);
    _ticks = ticks.listen((_) => add(const HomeTicked()));
  }

  final TodayRepository _todayRepository;
  final ResultsRepository _resultsRepository;
  final CandidateRepository _candidateRepository;
  final VoteRepository _voteRepository;
  final ReminderRepository _reminderRepository;
  final DateTime Function() _now;
  final Random _random;
  late final StreamSubscription<void> _ticks;

  DateTime? _nextRefresh;
  Closure? _knownClosure;
  DayResult? _latest;
  List<DayResult> _history = const [];
  MyDay? _myDay;
  String? _myDayRead;

  /// The day and round of a vote made from this phone, and the count it must
  /// show at least until the server's count catches up.
  (String, int, int)? _ownVote;

  @override
  Future<void> close() async {
    await _ticks.cancel();
    return super.close();
  }

  Future<void> _onRefreshed(
    HomeRefreshed event,
    Emitter<HomeState> emit,
  ) async {
    if (state is! HomeLoaded) emit(const HomeLoading());
    _myDayRead = null;
    await _load(emit);
  }

  Future<void> _onTicked(HomeTicked event, Emitter<HomeState> emit) async {
    // At the second of the closing, the screen changes at once, before the
    // results are even there.
    final shown = state;
    if (shown is HomeLoaded &&
        !shown.closing &&
        shown.today.openRound != null &&
        _isPast(shown.deadline)) {
      emit(shown.closingNow());
    }
    final next = _nextRefresh;
    if (next == null || _now().isBefore(next)) return;
    _nextRefresh = null;
    await _load(emit);
  }

  Future<void> _load(Emitter<HomeState> emit) async {
    try {
      final today = await _todayRepository.getToday();
      final readAt = _now();
      final candidates = await _candidateRepository.getCandidatesById();
      final open = today.openRound != null;
      final latest = await _latestResult(today.lastClosure);
      final round = today.openRound?.round;
      final votedBefore = round != null && (_myDay?.hasVoted(round) ?? false);
      final shownBefore = switch (state) {
        HomeLoaded(:final live?) when live.round == round => live.voters,
        _ => null,
      };
      final fetched = open ? await _todayRepository.getLive() : null;
      await _readMyDay(today.day);
      final live = _withOwnVote(
        fetched,
        today.day,
        votedBefore: votedBefore,
        shownBefore: shownBefore,
      );
      await _reminderRepository.sync(today.reminders);

      final deadline = today.deadline(readAt);
      emit(
        HomeLoaded(
          today: today,
          deadline: deadline,
          live: live,
          latest: latest,
          candidates: candidates,
          myDay: _myDay,
          history: _history,
          closing: today.openRound != null && _isPast(deadline),
        ),
      );
      _planNextRefresh(today, deadline);
    } on UpdateRequired {
      emit(const HomeUpdateRequired());
    } on ContentUnavailable {
      if (state is! HomeLoaded) emit(const HomeFailure());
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

  /// The server counts the voters every 30 seconds, and the files stay a few
  /// seconds in the cache. A vote just made from this phone shows at once:
  /// the count goes up by one until the server's count catches up, never
  /// twice. A vote found at the opening was already counted.
  Live? _withOwnVote(
    Live? live,
    String day, {
    required bool votedBefore,
    required int? shownBefore,
  }) {
    final round = live?.round;
    if (live == null || round == null) return live;
    final votedNow = _myDay?.hasVoted(round) ?? false;
    if (!votedBefore && votedNow && shownBefore != null) {
      _ownVote = (day, round, shownBefore + 1);
    }
    return switch (_ownVote) {
      (final votedOn, final votedIn, final floor)
          when votedOn == day && votedIn == round && floor > live.voters =>
        Live(round: round, voters: floor),
      _ => live,
    };
  }

  /// This is the only read that reaches the voting server, so it happens once
  /// per opening and per day, never on each refresh. A failure keeps the last
  /// known answer: it is only a detail of the screen.
  Future<void> _readMyDay(String day) async {
    if (day == _myDayRead) return;
    try {
      _myDay = await _voteRepository.getMyDay();
      _myDayRead = day;
      await _reminderRepository.syncRenewal(_myDay?.renewalEndsAt);
    } on VoteUnavailable {
      return;
    }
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

  bool _isPast(DateTime? deadline) {
    return deadline != null && !deadline.isAfter(_now());
  }

  DateTime _inSeconds(int seconds, int spread) {
    final delay = seconds + _random.nextInt(spread);
    return _now().add(Duration(seconds: delay));
  }
}
