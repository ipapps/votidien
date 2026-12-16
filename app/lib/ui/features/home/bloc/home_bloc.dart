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
import 'package:votidien/domain/models/own_vote.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/domain/models/today.dart';
import 'package:votidien/domain/use_cases/plan_refresh.dart';

part 'home_event.dart';
part 'home_state.dart';

/// The participation file is published every 30 seconds. A closing is
/// visible about 7 seconds later: 2 to publish, 5 of cache. The evening is a
/// meeting at a set time, so its spread stays short. While a closing is
/// awaited, the phone looks again every few seconds.
const _rhythm = RefreshRhythm(
  regular: (seconds: 30, spread: 10),
  closing: (seconds: 7, spread: 4),
  waiting: (seconds: 3, spread: 3),
);

class HomeBloc extends Bloc<HomeEvent, HomeState> {
  HomeBloc({
    required this._todayRepository,
    required this._resultsRepository,
    required this._candidateRepository,
    required this._voteRepository,
    required this._reminderRepository,
    required this._now,
    required this._random,
  }) : super(const HomeLoading()) {
    on<HomeBallotOpened>(_onBallotOpened);
    on<HomeTicked>(_onTicked);
    // One reading at a time: a refresh or a reading due during a reading
    // waits for it, then finds the next one already planned.
    on<HomeReading>(
      (event, emit) => switch (event) {
        HomeRefreshed() => _onRefreshed(emit),
        _HomeReadingDue() => _onReadingDue(emit),
      },
      transformer: (readings, handle) => readings.asyncExpand(handle),
    );
  }

  final TodayRepository _todayRepository;
  final ResultsRepository _resultsRepository;
  final CandidateRepository _candidateRepository;
  final VoteRepository _voteRepository;
  final ReminderRepository _reminderRepository;
  final DateTime Function() _now;
  final Random _random;

  Future<void> _onRefreshed(Emitter<HomeState> emit) async {
    if (state is! HomeLoaded) emit(const HomeLoading());
    await _load(emit, fresh: true);
  }

  void _onBallotOpened(HomeBallotOpened event, Emitter<HomeState> emit) {
    if (state case final HomeLoaded shown) {
      final ownVote = shown.ownVote.openBallot(shown.today.day, shown.live);
      emit(shown.copyWith(ownVote: ownVote));
    }
  }

  void _onTicked(HomeTicked event, Emitter<HomeState> emit) {
    // At the second of the closing, the screen changes at once, before the
    // results are even there, and even during a reading.
    if (state case final HomeLoaded shown
        when !shown.closing &&
            shown.today.openRound != null &&
            _isPast(shown.deadline)) {
      emit(shown.copyWith(closing: true));
    }
    if (_readingDue) add(const _HomeReadingDue());
  }

  Future<void> _onReadingDue(Emitter<HomeState> emit) async {
    if (_readingDue) await _load(emit, fresh: false);
  }

  bool get _readingDue {
    final next = switch (state) {
      HomeLoaded(:final nextRefresh) ||
      HomeFailure(:final nextRefresh) => nextRefresh,
      _ => null,
    };
    return next != null && !_now().isBefore(next);
  }

  /// A [fresh] read asks the voting server again, even on the same day.
  Future<void> _load(Emitter<HomeState> emit, {required bool fresh}) async {
    final shown = switch (state) {
      final HomeLoaded loaded => loaded,
      _ => null,
    };
    try {
      final today = await _todayRepository.getToday();
      final readAt = _now();
      final candidates = await _candidateRepository.getCandidatesById();
      final closure = today.lastClosure;
      final (latest, history) = await _results(closure, shown);
      final round = today.openRound?.round;
      final live = round == null ? null : await _todayRepository.getLive();
      final (myDay, myDayRead) = await _readMyDay(today.day, shown, fresh);
      await _reminderRepository.sync(today.reminders, day: today.day);

      // The ballot may have opened during the read: the vote counts from the
      // state as it is now.
      final ownVote = switch (state) {
        HomeLoaded(:final ownVote) => ownVote,
        _ => const OwnVote(),
      };
      final counted = ownVote.take(
        live,
        today.day,
        countedBefore:
            round != null && (shown?.myDay?.mayBeCounted(round) ?? false),
        votedNow: round != null && (myDay?.hasVoted(round) ?? false),
      );
      final deadline = today.deadline(readAt);
      emit(
        HomeLoaded(
          today: today,
          deadline: deadline,
          live: counted.onto(live, today.day),
          latest: latest,
          candidates: candidates,
          myDay: myDay,
          history: history,
          closing: round != null && _isPast(deadline),
          myDayRead: myDayRead,
          ownVote: counted,
          nextRefresh: _rhythm.next(
            now: _now(),
            deadline: deadline,
            resultsDue: closure != null && !(latest?.holds(closure) ?? false),
            random: _random,
          ),
        ),
      );
    } on UpdateRequired {
      emit(const HomeUpdateRequired());
    } on Object catch (failure) {
      // Whatever failed, the next reading comes at the usual pace, never at
      // the next second. A failure no repository expected stays visible.
      final retry = _rhythm.retry(_now(), _random);
      emit(switch (state) {
        final HomeLoaded loaded => loaded.copyWith(nextRefresh: retry),
        _ => HomeFailure(nextRefresh: retry),
      });
      if (failure is! ContentUnavailable) rethrow;
    }
  }

  /// Reads the history only while the results of the last closure are not
  /// shown yet. Until the file holds them, the screen keeps the day it had.
  Future<(DayResult?, List<DayResult>)> _results(
    Closure? closure,
    HomeLoaded? shown,
  ) async {
    final latest = shown?.latest;
    final history = shown?.history ?? const <DayResult>[];
    if (closure == null) return (null, history);
    if (latest != null && latest.holds(closure)) return (latest, history);

    final read = await _resultsRepository.getHistory();
    final day = read.where((day) => day.day == closure.day).firstOrNull;
    return (day ?? latest, read);
  }

  /// This is the only read that reaches the voting server, so it happens once
  /// per opening and per day, never on each refresh. A failure keeps the
  /// answer of the same day, which is only a detail of the screen. An answer
  /// of the day before would show a vote that was not made today.
  Future<(MyDay?, bool)> _readMyDay(
    String day,
    HomeLoaded? shown,
    bool fresh,
  ) async {
    final sameDay = shown?.today.day == day;
    if (sameDay && !fresh && shown?.myDayRead == true) {
      return (shown?.myDay, true);
    }
    try {
      final myDay = await _voteRepository.getMyDay();
      await _reminderRepository.syncRenewal(myDay?.renewalEndsAt);
      return (myDay, true);
    } on VoteUnavailable {
      return (sameDay ? shown?.myDay : null, false);
    }
  }

  bool _isPast(DateTime? deadline) {
    return deadline != null && !deadline.isAfter(_now());
  }
}
