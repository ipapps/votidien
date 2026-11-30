part of 'about_bloc.dart';

sealed class AboutEvent extends Equatable {
  const AboutEvent();

  @override
  List<Object> get props => [];
}

final class AboutStarted extends AboutEvent {
  const AboutStarted();
}

final class AboutRenewalStopped extends AboutEvent {
  const AboutRenewalStopped();
}

final class AboutRemindersChanged extends AboutEvent {
  const AboutRemindersChanged({required this.on});

  final bool on;

  @override
  List<Object> get props => [on];
}

final class AboutErasureConfirmed extends AboutEvent {
  const AboutErasureConfirmed();
}
