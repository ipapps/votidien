import 'package:flutter_test/flutter_test.dart';

import '../../tool/check_coverage.dart';

void main() {
  const lcov = '''
SF:lib/app.dart
DA:3,1
DA:4,2
end_of_record
SF:lib/domain/models/candidate.dart
DA:5,1
DA:6,0
end_of_record
''';

  test('accepts files whose lines all ran', () {
    expect(checkCoverage(lcov, ['lib/app.dart']), isEmpty);
  });

  test('reports a line that never ran', () {
    expect(checkCoverage(lcov, ['lib/domain/models/candidate.dart']), [
      'lib/domain/models/candidate.dart:6: no test runs this line',
    ]);
  });

  test('reports a file that no test imports', () {
    expect(checkCoverage(lcov, ['lib/ui/core/banner.dart']), [
      'lib/ui/core/banner.dart: no test imports this file',
    ]);
  });

  test('leaves main.dart out', () {
    expect(checkCoverage(lcov, ['lib/main.dart']), isEmpty);
  });
}
