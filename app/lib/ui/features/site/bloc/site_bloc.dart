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
import 'package:votidien/domain/models/own_vote.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/domain/models/today.dart';
import 'package:votidien/domain/use_cases/plan_refresh.dart';

part 'site_event.dart';
part 'site_state.dart';

/// The participation file is published every 30 seconds, and the browsers
/// spread out over 10 more. A closing is visible about 7 seconds later: 2 to
/// publish, 5 of cache. While a closing is awaited, the page looks again
/// every few seconds.
const _rhythm = RefreshRhythm(
  regular: (seconds: 30, spread: 10),
  closing: (seconds: 8, spread: 7),
  waiting: (seconds: 5, spread: 5),
);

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
  }) : super(const SiteLoading()) {
    on<SiteRefreshed>(_onRefreshed);
    on<SiteBallotOpened>(_onBallotOpened);
    // One second at a time: a second that comes during a read waits for it,
    // and then finds the next read already planned.
    on<SiteTicked>(
      _onTicked,
      transformer: (ticks, handle) => ticks.asyncExpand(handle),
    );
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
    await _load(emit, fresh: true);
  }

  void _onBallotOpened(SiteBallotOpened event, Emitter<SiteState> emit) {
    if (state case final SiteLoaded shown) {
      final ownVote = shown.ownVote.openBallot(shown.today.day, shown.live);
      emit(shown.copyWith(ownVote: ownVote));
    }
  }

  Future<void> _onTicked(SiteTicked event, Emitter<SiteState> emit) async {
    final next = switch (state) {
      SiteLoaded(:final nextRefresh) ||
      SiteFailure(:final nextRefresh) => nextRefresh,
      _ => null,
    };
    if (next == null || _now().isBefore(next)) return;
    await _load(emit, fresh: false);
  }

  /// A [fresh] read asks the voting server again, even on the same day.
  Future<void> _load(Emitter<SiteState> emit, {required bool fresh}) async {
    final shown = switch (state) {
      final SiteLoaded loaded => loaded,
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
      final (myDay, voting, myDayRead) = await _readMyDay(today, shown, fresh);

      // The ballot may have opened during the read: the vote counts from the
      // state as it is now.
      final ownVote = switch (state) {
        SiteLoaded(:final ownVote) => ownVote,
        _ => const OwnVote(),
      };
      final counted = ownVote.take(
        live,
        today.day,
        countedBefore:
            round != null && (shown?.myDay?.mayBeCounted(round) ?? false),
        votedNow:
            round != null &&
            switch (myDay) {
              // A vote of the website starts no renewal: one that runs now
              // was already counted, even if it only shows since the sign-in.
              final MyDay voter when !voter.renewing => voter.hasVoted(round),
              _ => false,
            },
      );
      final deadline = today.deadline(readAt);
      emit(
        SiteLoaded(
          today: today,
          deadline: deadline,
          live: counted.onto(live, today.day),
          latest: latest,
          candidates: candidates,
          history: history,
          voting: voting,
          myDay: myDay,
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
      emit(const SiteUpdateRequired());
    } on ContentUnavailable {
      final retry = _rhythm.retry(_now(), _random);
      emit(switch (state) {
        final SiteLoaded loaded => loaded.copyWith(nextRefresh: retry),
        _ => SiteFailure(nextRefresh: retry),
      });
    }
  }

  /// Reads the history only while the results of the last closure are not
  /// shown yet. Until the file holds them, the page keeps the day it had.
  Future<(DayResult?, List<DayResult>)> _results(
    Closure? closure,
    SiteLoaded? shown,
  ) async {
    final latest = shown?.latest;
    final history = shown?.history ?? const <DayResult>[];
    if (closure == null) return (null, history);
    if (latest != null && latest.holds(closure)) return (latest, history);

    final read = await _resultsRepository.getHistory();
    final day = read.where((day) => day.day == closure.day).firstOrNull;
    return (day ?? latest, read);
  }

  /// Read once a day while a round is open, and each time the page comes
  /// back, as in the app. When the server does not answer, the page keeps
  /// what it knew that same day.
  Future<(MyDay?, SiteVoting, bool)> _readMyDay(
    Today today,
    SiteLoaded? shown,
    bool fresh,
  ) async {
    final votes = _voteRepository;
    if (votes == null) return (null, SiteVoting.none, false);
    final sameDay = shown?.today.day == today.day;
    final kept = sameDay ? shown?.myDay : null;
    final voting = shown?.voting ?? SiteVoting.open;
    final known = sameDay && !fresh && shown?.myDayRead == true;
    if (known || today.openRound == null) return (kept, voting, known);
    try {
      return (await votes.getMyDay(), SiteVoting.open, true);
    } on WebVoteClosed {
      return (null, SiteVoting.closed, true);
    } on VoteUnavailable {
      return (kept, voting, false);
    }
  }
}
