// Fails unless every line of `lib/` is executed by a test.
//
// Usage, from app/, after `flutter test --coverage`:
//   dart run tool/check_coverage.dart
// `flutter test` only reports files that a test imports, so this also walks
// `lib/` to catch a file that no test reaches.

import 'dart:io';

/// Only wires the real services and calls `runApp`: nothing to assert on.
const _excluded = {'lib/main.dart'};

/// A const constructor has no body. A test builds it as a constant, when the
/// test is compiled, and the report counts its line only in the compile that
/// first met that constant: whether it shows as run depends on the order of
/// the test files. Its line is not judged.
final _constConstructor = RegExp(r'^\s*const [A-Z]\w*(\.\w+)?\(');

/// Returns one message per uncovered line or unreached file of [sources],
/// which maps each file of `lib/` to its text.
List<String> checkCoverage(String lcov, Map<String, String> sources) {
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
    for (final MapEntry(key: path, value: source) in sources.entries)
      if (!_excluded.contains(path))
        ...switch (uncoveredLines[path]) {
          null => ['$path: no test imports this file'],
          final lines => [
            for (final number in lines)
              if (!_isConstConstructor(source, number))
                '$path:$number: no test runs this line',
          ],
        },
  ];
}

bool _isConstConstructor(String source, int number) {
  final line = source.split('\n').elementAtOrNull(number - 1);
  return line != null && _constConstructor.hasMatch(line);
}

void main() {
  final report = File('coverage/lcov.info');
  if (!report.existsSync()) {
    stderr.writeln('Missing report: run flutter test --coverage first');
    exitCode = 1;
    return;
  }

  final sources = {
    for (final file in Directory('lib').listSync(recursive: true))
      if (file is File &&
          file.path.endsWith('.dart') &&
          !file.path.startsWith('lib/l10n/'))
        file.path: file.readAsStringSync(),
  };

  final problems = checkCoverage(report.readAsStringSync(), sources);
  if (problems.isEmpty) return;

  stderr.writeln(problems.join('\n'));
  exitCode = 1;
}
