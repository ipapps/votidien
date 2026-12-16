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
      final deadline = today.deadline(readAt);
      if (open == null || _isPast(deadline)) {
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
          deadline: deadline,
          candidates: ballot,
          lastChoice: myDay == null || open.round != 1
              ? null
              : await _lastChoiceOn(ballot),
          renew: await _startsRenewing(myDay),
          // The website renews nothing, so no renewal of the app shows there.
          renewalRunning:
              _reminderRepository != null && (myDay?.renewing ?? false),
        ),
      );
    } on WebVoteClosed {
      emit(const VoteWebClosed());
    } on Exception {
      emit(const VoteFailure());
    }
  }

  bool _isPast(DateTime? deadline) =>
      deadline != null && !_now().isBefore(deadline);

  /// The switch starts on, unless the last vote left it off. A renewal that
  /// runs always shows. Nothing is renewed on the website.
  Future<bool> _startsRenewing(MyDay? myDay) async {
    if (_reminderRepository == null) return false;
    return (myDay?.renewing ?? false) || await _voteRepository.wantsRenewal();
  }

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
            ? ballot.copyWith(
                unpick: true,
                signInNeeded: false,
                problem: false,
              )
            : ballot.copyWith(
                pickedId: event.candidateId,
                blankPicked: false,
                signInNeeded: false,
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
          signInNeeded: false,
          problem: false,
        ),
      );
    }
  }

  void _onRenewalChanged(VoteRenewalChanged event, Emitter<VoteState> emit) {
    if (state case final VoteBallot ballot) {
      emit(ballot.copyWith(renew: event.renew, signInNeeded: false));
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

  /// Only sends the ballot that asked for the sign-in. The back button of a
  /// browser closes that screen without a word, so the person may have changed
  /// the ballot since: « Voter » has to be pressed again.
  Future<void> _onSignInFinished(
    VoteSignInFinished event,
    Emitter<VoteState> emit,
  ) async {
    if (state case final VoteBallot ballot when ballot.signInNeeded) {
      final waiting = ballot.copyWith(signInNeeded: false);
      if (event.signedIn) {
        await _send(waiting, emit);
      } else {
        emit(waiting);
      }
    }
  }

  Future<void> _send(VoteBallot ballot, Emitter<VoteState> emit) async {
    final choice = ballot.choice;
    if (choice == null) return;
    // Left open past its closing, the ballot may be the one of yesterday, with
    // another duel: the person gets the ballot of now instead.
    if (_isPast(ballot.deadline)) {
      return _onStarted(const VoteStarted(), emit);
    }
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
          extendsRenewal: ballot.renew && ballot.keepsRenewal,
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
