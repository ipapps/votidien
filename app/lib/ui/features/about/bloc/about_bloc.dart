import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:votidien/data/repositories/reminder_repository.dart';
import 'package:votidien/data/repositories/session_repository.dart';
import 'package:votidien/data/repositories/today_repository.dart';
import 'package:votidien/data/repositories/vote_repository.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/today.dart';

part 'about_event.dart';
part 'about_state.dart';

class AboutBloc extends Bloc<AboutEvent, AboutState> {
  AboutBloc({
    required this._sessionRepository,
    required this._voteRepository,
    required this._reminderRepository,
    required this._todayRepository,
  }) : super(const AboutLoading()) {
    // One action at a time: coming back to the app during an erasure waits
    // for it, then reads the page again.
    on<AboutEvent>(
      (event, emit) => switch (event) {
        AboutStarted() => _onStarted(emit),
        AboutRenewalStopped() => _onRenewalStopped(emit),
        AboutErasureConfirmed() => _onErasureConfirmed(emit),
        AboutRemindersChanged(:final on) => _onRemindersChanged(on, emit),
      },
      transformer: (events, handle) => events.asyncExpand(handle),
    );
  }

  final SessionRepository _sessionRepository;
  final VoteRepository _voteRepository;
  final ReminderRepository _reminderRepository;
  final TodayRepository _todayRepository;

  Future<AboutLoaded> _read({AboutNotice? notice}) async {
    final reminders = await _reminderRepository.isEnabled();
    final hours = await _hours();
    try {
      final myDay = await _voteRepository.getMyDay();
      return AboutLoaded(
        signedIn: myDay != null,
        renewing: myDay?.renewing ?? false,
        reminders: reminders,
        hours: hours,
        notice: notice,
      );
    } on VoteUnavailable {
      final token = await _sessionRepository.readToken();
      return AboutLoaded(
        signedIn: token != null,
        reminders: reminders,
        hours: hours,
        notice: notice,
      );
    }
  }

  /// The hours of the reminders, as the server publishes them. Without the
  /// file, the screen simply does not say them.
  Future<VotingHours?> _hours() async {
    try {
      return (await _todayRepository.getToday()).hours;
    } on Exception {
      return null;
    }
  }

  Future<void> _onStarted(Emitter<AboutState> emit) async {
    emit(await _read());
  }

  Future<void> _onRenewalStopped(Emitter<AboutState> emit) async {
    await _act(
      emit,
      action: () async {
        await _voteRepository.stopRenewal();
        await _reminderRepository.syncRenewal(null);
      },
      success: AboutNotice.renewalStopped,
    );
  }

  Future<void> _onErasureConfirmed(Emitter<AboutState> emit) async {
    await _act(
      emit,
      action: () async {
        await _voteRepository.forgetMe();
        await _reminderRepository.syncRenewal(null);
      },
      success: AboutNotice.erased,
    );
  }

  Future<void> _onRemindersChanged(bool on, Emitter<AboutState> emit) async {
    if (!on) {
      await _reminderRepository.disable();
      emit(await _read());
    } else if (await _reminderRepository.enable()) {
      emit(await _read());
    } else {
      emit(await _read(notice: AboutNotice.remindersRefused));
    }
  }

  Future<void> _act(
    Emitter<AboutState> emit, {
    required Future<void> Function() action,
    required AboutNotice success,
  }) async {
    emit(const AboutLoading());
    try {
      await action();
      emit(await _read(notice: success));
    } on SessionRequired {
      emit(await _read());
    } on VoteUnavailable {
      emit(await _read(notice: AboutNotice.failed));
    }
  }
}
