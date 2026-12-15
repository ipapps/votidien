// Fails unless every line of `lib/` is executed by a test.
//
// Usage, from app/, after `flutter test --coverage`:
//   dart run tool/check_coverage.dart
// `flutter test` only reports files that a test imports, so this also walks
// `lib/` to catch a file that no test reaches.

import 'dart:io';

/// Only wires the real services and calls `runApp`: nothing to assert on.
const _excluded = {'lib/main.dart'};

/// Returns one message per uncovered line or unreached file of [libFiles].
List<String> checkCoverage(String lcov, Iterable<String> libFiles) {
  final uncoveredLines = <String, List<int>>{};
  String? file;
  for (final line in lcov.split('\n')) {
    if (line.startsWith('SF:')) {
      file = line.substring(3);
      uncoveredLines[file] = [];
    } else if (line.startsWith('DA:') && file != null) {
      final [number, hits, ...] = line.substring(3).split(',');
      if (hits == '0') uncoveredLines[file]!.add(int.parse(number));
    }
  }

  return [
    for (final path in libFiles)
      if (!_excluded.contains(path))
        if (uncoveredLines[path] case final lines?)
          for (final number in lines) '$path:$number: no test runs this line'
        else
          '$path: no test imports this file',
  ];
}

void main() {
  final report = File('coverage/lcov.info');
  if (!report.existsSync()) {
    stderr.writeln('Missing report: run flutter test --coverage first');
    exitCode = 1;
    return;
  }

  final libFiles = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .map((file) => file.path)
      .where((path) => path.endsWith('.dart'))
      .where((path) => !path.startsWith('lib/l10n/'));

  final problems = checkCoverage(report.readAsStringSync(), libFiles);
  if (problems.isEmpty) return;

  stderr.writeln(problems.join('\n'));
  exitCode = 1;
}
