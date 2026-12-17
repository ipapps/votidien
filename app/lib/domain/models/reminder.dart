import 'package:equatable/equatable.dart';

/// The server names these moments, and the texts never give a result: nothing
/// is known when the phone programs them.
enum ReminderKind {
  voteOpens('Le vote est ouvert', 'Le 1er tour du jour commence.'),
  duelOpens('Le vote est ouvert', 'Le duel du jour commence.'),
  firstResults('Le 1er tour est clos', 'Le classement du jour vous attend.'),
  dayResults('Le résultat du soir est tombé', 'Découvrez le duel du soir.'),

  /// Only this phone knows this one: the server never lists it.
  renewalEnded(
    'Reconduction terminée',
    'Vos 7 jours de vote reconduit sont finis.',
  );

  const ReminderKind(this.title, this.body);

  final String title;
  final String body;

  /// The opening reaches the voting server, so the phones spread out over a
  /// few minutes. A result waits for the files to be published.
  bool get opensAVote => this == voteOpens || this == duelOpens;
}

class Reminder extends Equatable {
  const Reminder({required this.at, required this.kind, this.last = false});

  final DateTime at;
  final ReminderKind kind;

  /// The first reminder of the last day this phone knows of: past that
  /// evening, nothing rings until the app is opened again. The phone knows
  /// seven days, so that day comes six days after the app was last opened.
  final bool last;

  String get title => kind.title;

  String get body => last
      ? "Vous n'avez pas ouvert Votidien depuis 6 jours. "
            "Vos rappels s'arrêtent ce soir."
      : kind.body;

  @override
  List<Object> get props => [at, kind, last];
}
