part of 'about_bloc.dart';

enum AboutNotice { renewalStopped, erased, failed, remindersRefused }

sealed class AboutState extends Equatable {
  const AboutState();

  @override
  List<Object?> get props => [];
}

final class AboutLoading extends AboutState {
  const AboutLoading();
}

final class AboutLoaded extends AboutState {
  const AboutLoaded({
    required this.signedIn,
    this.renewing = false,
    this.reminders = false,
    this.hours,
    this.notice,
  });

  final bool signedIn;
  final bool renewing;
  final bool reminders;

  /// When the reminders ring: the opening and the two closings.
  final VotingHours? hours;
  final AboutNotice? notice;

  @override
  List<Object?> get props => [signedIn, renewing, reminders, hours, notice];
}
