import 'package:equatable/equatable.dart';

enum Sex { female, male }

class Candidate extends Equatable {
  const Candidate({
    required this.id,
    required this.name,
    required this.sex,
    required this.birthDate,
    required this.party,
    required this.logoUrl,
    required this.photoUrl,
    required this.programUrl,
    required this.active,
  });

  final String id;
  final String name;

  final Sex sex;
  final DateTime birthDate;
  final String party;

  /// Null when the party has no logo published.
  final Uri? logoUrl;

  final Uri photoUrl;
  final Uri programUrl;

  /// A withdrawn candidate stays listed, so that the history keeps their name.
  final bool active;

  /// What the evening of a win calls them.
  String get title => sex == Sex.female ? 'Présidente' : 'Président';

  /// The word on the winner of a second round.
  String get elected => sex == Sex.female ? 'Élue' : 'Élu';

  @override
  List<Object?> get props => [
    id,
    name,
    sex,
    birthDate,
    party,
    logoUrl,
    photoUrl,
    programUrl,
    active,
  ];
}
