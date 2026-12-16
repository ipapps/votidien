import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/candidate.dart';

import '../../helpers/equality.dart';
import '../../helpers/fixtures.dart';

void main() {
  test('the word for the winner follows from the sex', () {
    expect(candidate('a', sex: Sex.female).elected, 'Élue');
    expect(candidate('a').elected, 'Élu');
  });

  test('the title follows from the sex', () {
    expect(candidate('a', sex: Sex.female).title, 'Présidente');
    expect(candidate('a').title, 'Président');
  });

  test('each field tells two candidates apart', () {
    Candidate build({
      String id = 'a',
      String name = 'Nom',
      Sex sex = Sex.male,
      int birthYear = 1970,
      String party = 'Parti',
      String? logo = 'logo',
      String photo = 'photo',
      String program = 'program',
      bool active = true,
    }) {
      return Candidate(
        id: id,
        name: name,
        sex: sex,
        birthDate: DateTime(birthYear),
        party: party,
        logoUrl: logo == null ? null : Uri.parse('https://cdn.test/$logo.png'),
        photoUrl: Uri.parse('https://cdn.test/$photo.png'),
        programUrl: Uri.parse('https://example.org/$program'),
        active: active,
      );
    }

    expect(build(), build());
    expectEachFieldCounts(build(), [
      build(id: 'b'),
      build(name: 'Autre'),
      build(sex: Sex.female),
      build(birthYear: 1971),
      build(party: 'Autre parti'),
      build(logo: null),
      build(photo: 'other'),
      build(program: 'other'),
      build(active: false),
    ]);
  });
}
