import 'package:votidien/domain/models/candidate.dart';

Sex _sexOf(String value) {
  return switch (value) {
    'F' => Sex.female,
    'M' => Sex.male,
    _ => throw const FormatException('sex'),
  };
}

class CandidateApiModel {
  const CandidateApiModel({
    required this.id,
    required this.name,
    required this.sex,
    required this.birthDate,
    required this.party,
    required this.partyLogo,
    required this.photo,
    required this.programUrl,
    required this.active,
  });

  factory CandidateApiModel.fromJson(Map<String, dynamic> json) {
    return switch (json) {
      {
        'id': final String id,
        'name': final String name,
        'sex': final String sex,
        'birth_date': final String birthDate,
        'party': final String party,
        'party_logo': final String? partyLogo,
        'photo': final String photo,
        'program_url': final String programUrl,
        'active': final bool active,
      } =>
        CandidateApiModel(
          id: id,
          name: name,
          sex: _sexOf(sex),
          birthDate: birthDate,
          party: party,
          partyLogo: partyLogo,
          photo: photo,
          programUrl: programUrl,
          active: active,
        ),
      _ => throw const FormatException('candidate'),
    };
  }

  final String id;
  final String name;
  final Sex sex;
  final String birthDate;
  final String party;

  /// A path relative to the public files.
  final String? partyLogo;

  /// A path relative to the public files.
  final String photo;
  final String programUrl;
  final bool active;

  Candidate toDomain(Uri filesUrl) {
    return Candidate(
      id: id,
      name: name,
      sex: sex,
      birthDate: DateTime.parse(birthDate),
      party: party,
      logoUrl: partyLogo == null ? null : filesUrl.resolve(partyLogo!),
      photoUrl: filesUrl.resolve(photo),
      programUrl: Uri.parse(programUrl),
      active: active,
    );
  }
}
