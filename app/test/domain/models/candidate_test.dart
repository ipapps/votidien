import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/candidate.dart';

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
}
