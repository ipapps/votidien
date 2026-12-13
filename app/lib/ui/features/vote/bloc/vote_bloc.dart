import 'dart:math';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/data/repositories/reminder_repository.dart';
import 'package:votidien/data/repositories/today_repository.dart';
import 'package:votidien/data/repositories/vote_repository.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/ballot_choice.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/today.dart';

part 'vote_event.dart';
part 'vote_state.dart';

class VoteBloc extends Bloc<VoteEvent, VoteState> {
  VoteBloc({
    required this._todayRepository,
    required this._candidateRepository,
    required this._voteRepository,
    required this._now,
    required this._random,
    this._reminderRepository,
  }) : super(const VoteLoading()) {
    on<VoteStarted>(_onStarted);
    on<VoteCandidatePicked>(_onCandidatePicked);
    on<VoteBlankPicked>(_onBlankPicked);
    on<VoteRenewalChanged>(_onRenewalChanged);
    on<VoteSubmitted>(_onSubmitted);
    on<VoteSignInFinished>(_onSignInFinished);
    on<VoteRemindersRequested>(_onRemindersRequested);
  }

  final TodayRepository _todayRepository;
  final CandidateRepository _candidateRepository;
  final BallotRepository _voteRepository;

  /// Null on the website, which cannot ring when a renewal ends: there it
  /// neither renews a vote nor offers a reminder.
  final ReminderRepository? _reminderRepository;
  final DateTime Function() _now;
  final Random _random;

  Future<void> _onStarted(VoteStarted event, Emitter<VoteState> emit) async {
    emit(const VoteLoading());
    try {
      final today = await _todayRepository.getToday();
      final readAt = _now();
      final open = today.openRound;
      if (open == null) {
        emit(const VoteClosed());
        return;
      }

      final candidates = await _candidateRepository.getCandidates();
      final myDay = await _voteRepository.getMyDay();
      if (myDay != null && myDay.hasVoted(open.round)) {
        final choice = await _voteRepository.getChoice(
          day: today.day,
          round: open.round,
        );
        emit(
          VoteAlreadyCast(
            round: open.round,
            closesAt: open.closesAt,
            choice: switch (choice) {
              CandidateChoice(:final candidateId) =>
                candidates.where((c) => c.id == candidateId).firstOrNull,
              _ => null,
            },
            blank: choice is BlankChoice,
          ),
        );
        return;
      }

      final ballot = _ballotOf(candidates, today);
      emit(
        VoteBallot(
          day: today.day,
          round: open.round,
          closesAt: open.closesAt,
          deadline: today.deadline(readAt),
          candidates: ballot,
          lastChoice: myDay == null || open.round != 1
              ? null
              : await _lastChoiceOn(ballot),
          renew: _renews && (myDay?.renewing ?? false),
        ),
      );
    } on WebVoteClosed {
      emit(const VoteWebClosed());
    } on Exception {
      emit(const VoteFailure());
    }
  }

  bool get _renews => _reminderRepository != null;

  /// The last vote of this phone, never for a candidate off the ballot: a
  /// withdrawn one simply leaves the top of the list.
  Future<BallotChoice?> _lastChoiceOn(List<Candidate> ballot) async {
    final last = await _voteRepository.getLastChoice(round: 1);
    return switch (last) {
      CandidateChoice(:final candidateId)
          when !ballot.any((candidate) => candidate.id == candidateId) =>
        null,
      _ => last,
    };
  }

  /// Nobody gets the top of the list twice: the order changes at each opening.
  List<Candidate> _ballotOf(List<Candidate> candidates, Today today) {
    final duel = today.openRound?.round == 2 ? today.duel : null;
    return candidates
        .where(
          (candidate) => duel == null
              ? candidate.active
              : duel.candidateIds.contains(candidate.id),
        )
        .toList()
      ..shuffle(_random);
  }

  void _onCandidatePicked(
    VoteCandidatePicked event,
    Emitter<VoteState> emit,
  ) {
    if (state case final VoteBallot ballot when !ballot.submitting) {
      final again = ballot.pickedId == event.candidateId;
      emit(
        again
            ? ballot.copyWith(unpick: true, problem: false)
            : ballot.copyWith(
                pickedId: event.candidateId,
                blankPicked: false,
                problem: false,
              ),
      );
    }
  }

  void _onBlankPicked(VoteBlankPicked event, Emitter<VoteState> emit) {
    if (state case final VoteBallot ballot when !ballot.submitting) {
      emit(
        ballot.copyWith(
          blankPicked: !ballot.blankPicked,
          unpick: true,
          problem: false,
        ),
      );
    }
  }

  void _onRenewalChanged(VoteRenewalChanged event, Emitter<VoteState> emit) {
    if (state case final VoteBallot ballot) {
      emit(ballot.copyWith(renew: event.renew));
    }
  }

  Future<void> _onSubmitted(
    VoteSubmitted event,
    Emitter<VoteState> emit,
  ) async {
    if (state case final VoteBallot ballot
        when ballot.choice != null && !ballot.submitting) {
      await _send(ballot, emit);
    }
  }

  Future<void> _onSignInFinished(
    VoteSignInFinished event,
    Emitter<VoteState> emit,
  ) async {
    if (state case final VoteBallot ballot) {
      final waiting = ballot.copyWith(signInNeeded: false);
      if (event.signedIn) {
        await _sendAfterSignIn(waiting, emit);
      } else {
        emit(waiting);
      }
    }
  }

  /// Without a session the box could not show a running renewal. Nobody
  /// unticked it, so this vote must not stop it. A vote of the website leaves
  /// it alone anyway.
  Future<void> _sendAfterSignIn(
    VoteBallot ballot,
    Emitter<VoteState> emit,
  ) async {
    if (!_renews) return _send(ballot, emit);
    try {
      final myDay = await _voteRepository.getMyDay();
      final renew = ballot.renew || (myDay?.renewing ?? false);
      await _send(ballot.copyWith(renew: renew), emit);
    } on VoteUnavailable {
      emit(const VoteFailure());
    }
  }

  Future<void> _send(VoteBallot ballot, Emitter<VoteState> emit) async {
    final choice = ballot.choice;
    if (choice == null) return;
    // The back button of a browser closes the sign-in without a word: what it
    // left must not open that screen twice.
    emit(
      ballot.copyWith(submitting: true, signInNeeded: false, problem: false),
    );
    try {
      await _voteRepository.vote(
        day: ballot.day,
        round: ballot.round,
        choice: choice,
        renew: ballot.renew,
      );
      emit(
        VoteDone(
          closesAt: ballot.closesAt,
          renewing: ballot.renew,
          offersReminders: !(await _reminderRepository?.isEnabled() ?? true),
          ballotName: switch (choice) {
            CandidateChoice(:final candidateId) =>
              ballot.candidates
                  .where((candidate) => candidate.id == candidateId)
                  .firstOrNull
                  ?.name,
            BlankChoice() => null,
          },
        ),
      );
      if (ballot.renew) {
        await _followRenewal();
      } else {
        await _reminderRepository?.syncRenewal(null);
      }
    } on SessionRequired {
      emit(ballot.copyWith(signInNeeded: true));
    } on WebVoteClosed {
      emit(const VoteWebClosed());
    } on VoteUnavailable {
      emit(ballot.copyWith(problem: true));
    } on VoteRefused catch (refused) {
      emit(_afterRefusal(refused.reason, ballot));
    }
  }

  /// The phone rings when the renewal ends, even if the app stays closed. The
  /// vote is already in, so a failure here waits for the next opening.
  Future<void> _followRenewal() async {
    await _reminderRepository?.askForRenewalEnd();
    try {
      final myDay = await _voteRepository.getMyDay();
      await _reminderRepository?.syncRenewal(myDay?.renewalEndsAt);
    } on VoteUnavailable {
      return;
    }
  }

  /// A refusal needs no comment: the offer simply goes away.
  Future<void> _onRemindersRequested(
    VoteRemindersRequested event,
    Emitter<VoteState> emit,
  ) async {
    if (state case final VoteDone done) {
      await _reminderRepository?.enable();
      emit(
        VoteDone(
          closesAt: done.closesAt,
          renewing: done.renewing,
          offersReminders: false,
          ballotName: done.ballotName,
        ),
      );
    }
  }

  VoteState _afterRefusal(VoteRefusal reason, VoteBallot ballot) {
    return switch (reason) {
      VoteRefusal.alreadyVoted => VoteAlreadyCast(
        round: ballot.round,
        closesAt: ballot.closesAt,
        choice: null,
      ),
      VoteRefusal.roundClosed => const VoteClosed(),
      VoteRefusal.notAllowed => ballot.copyWith(problem: true),
    };
  }
}
