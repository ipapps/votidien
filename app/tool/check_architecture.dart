// Project rules that `flutter analyze` and `bloc lint` cannot express.
//
// Usage, from app/: dart run tool/check_architecture.dart
// Exit code: 0 if clean, 1 if any rule is broken. Every message says what to
// do instead, because the main reader is an LLM that has to fix the code.

import 'dart:io';

const _package = 'votidien';
const _maxLinesPerFile = 300;

/// The only places a file may live under `lib/`.
final _allowedLocations = <RegExp>[
  RegExp(r'^lib/(main|main_test|app)\.dart$'),
  RegExp(r'^lib/domain/(models|use_cases)/\w+\.dart$'),
  RegExp(r'^lib/data/(models|repositories|services)/\w+\.dart$'),
  RegExp(r'^lib/ui/core/.+\.dart$'),
  RegExp(r'^lib/ui/features/\w+/(bloc/\w+|views/.+)\.dart$'),
];

/// Files that cannot exist without a test at the same path under `test/`.
final _needsTest = RegExp(
  r'^lib/(data/(repositories|services)/\w+'
  r'|ui/features/\w+/bloc/\w+_bloc'
  r'|ui/features/\w+/views/\w+_page)\.dart$',
);

/// What each layer must not import. Project files are matched by their path
/// from the app root, everything else by its import URI.
const _forbiddenImports = <String, List<String>>{
  'domain': [
    'dart:io',
    'dart:ui',
    'package:bloc/',
    'package:flutter/',
    'package:flutter_bloc/',
    'package:http/',
    'lib/data/',
    'lib/ui/',
  ],
  'data': [
    'package:bloc/',
    'package:flutter/',
    'package:flutter_bloc/',
    'lib/ui/',
  ],
  'bloc': [
    'package:flutter/',
    'package:http/',
    'lib/data/models/',
    'lib/data/services/',
    'lib/ui/',
  ],
  'page': ['package:http/', 'lib/data/models/', 'lib/data/services/'],
  'view': ['package:http/', 'lib/data/'],
};

/// Packages that would open a second way of doing what Bloc and mocktail do.
const _bannedPackages = {
  'flutter_hooks',
  'flutter_mobx',
  'flutter_riverpod',
  'get',
  'get_it',
  'hooks_riverpod',
  'injectable',
  'mobx',
  'mockito',
  'provider',
  'riverpod',
};

const _useBloc = 'use a Bloc, see the flutter-implement-bloc skill';

final _bannedCode = <RegExp, String>{
  RegExp(r'\bChangeNotifier\b'): 'ChangeNotifier is banned: $_useBloc',
  RegExp(r'\bValueNotifier\b'): 'ValueNotifier is banned: $_useBloc',
  RegExp(r'\bCubit\b'): 'Cubit is banned: $_useBloc',
};

final _setState = RegExp(r'\bsetState\s*\(');
final _ignoreComment = RegExp(r'//\s*ignore(_for_file)?\s*:');
final _directive = RegExp(r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''');

class Violation {
  const Violation(this.path, this.line, this.message);

  final String path;
  final int line;
  final String message;

  @override
  String toString() => '$path:$line: $message';
}

List<Violation> checkProject(Directory root) {
  return [
    for (final path in _dartFiles(root, 'lib'))
      ..._checkLibFile(root, path, _readLines(root, path)),
    for (final path in _dartFiles(root, 'test'))
      ..._checkSharedRules(path, _readLines(root, path)),
  ];
}

List<Violation> _checkLibFile(Directory root, String path, List<String> lines) {
  final violations = _checkSharedRules(path, lines);

  if (!_allowedLocations.any((location) => location.hasMatch(path))) {
    violations.add(
      Violation(
        path,
        1,
        'File outside the project layout: see the Project Structure section '
        'of the flutter-apply-architecture-best-practices skill',
      ),
    );
  }
  if (lines.length > _maxLinesPerFile) {
    violations.add(
      Violation(
        path,
        _maxLinesPerFile,
        '${lines.length} lines, the limit is $_maxLinesPerFile: split this '
        'file into smaller widgets or classes',
      ),
    );
  }
  if (_needsTest.hasMatch(path)) {
    final testPath = path
        .replaceFirst('lib/', 'test/')
        .replaceFirst(RegExp(r'\.dart$'), '_test.dart');
    if (!File('${root.path}/$testPath').existsSync()) {
      violations.add(Violation(path, 1, 'Missing test: create $testPath'));
    }
  }

  final forbidden = _forbiddenImports[_layerOf(path)] ?? const <String>[];
  for (final (index, line) in lines.indexed) {
    final import = _directive.firstMatch(line)?.group(1);
    if (import != null) {
      final target = _resolveImport(path, import);
      for (final prefix in forbidden) {
        if (target.startsWith(prefix)) {
          violations.add(
            Violation(
              path,
              index + 1,
              '${_layerOf(path)} layer must not import $prefix: see the '
              'Dependency Rules of the '
              'flutter-apply-architecture-best-practices skill',
            ),
          );
        }
      }
    }

    final code = line.split('//').first;
    for (final MapEntry(key: pattern, value: message) in _bannedCode.entries) {
      if (pattern.hasMatch(code)) {
        violations.add(Violation(path, index + 1, message));
      }
    }
    if (path.startsWith('lib/ui/features/') && _setState.hasMatch(code)) {
      violations.add(
        Violation(
          path,
          index + 1,
          'setState is banned in features: $_useBloc. Purely visual state '
          'belongs in a shared widget in lib/ui/core/',
        ),
      );
    }
  }
  return violations;
}

/// Rules that apply to tests as much as to production code.
List<Violation> _checkSharedRules(String path, List<String> lines) {
  final violations = <Violation>[];
  for (final (index, line) in lines.indexed) {
    if (_ignoreComment.hasMatch(line)) {
      violations.add(
        Violation(
          path,
          index + 1,
          'Suppressing a diagnostic is banned: fix the code, or ask the user '
          'if the diagnostic is wrong',
        ),
      );
    }
    final import = _directive.firstMatch(line)?.group(1);
    final package = import == null ? null : _packageOf(import);
    if (_bannedPackages.contains(package)) {
      violations.add(
        Violation(
          path,
          index + 1,
          'package:$package is banned: flutter_bloc manages state and '
          'dependencies, mocktail mocks them in tests',
        ),
      );
    }
  }
  return violations;
}

String? _layerOf(String path) {
  if (path.startsWith('lib/domain/')) return 'domain';
  if (path.startsWith('lib/data/')) return 'data';
  if (!path.startsWith('lib/ui/')) return null;
  if (path.contains('/bloc/')) return 'bloc';
  return path.endsWith('_page.dart') ? 'page' : 'view';
}

String _resolveImport(String path, String import) {
  if (import.startsWith('package:$_package/')) {
    return import.replaceFirst('package:$_package/', 'lib/');
  }
  return import.contains(':') ? import : Uri.parse(path).resolve(import).path;
}

String? _packageOf(String import) {
  if (!import.startsWith('package:')) return null;
  return import.substring('package:'.length).split('/').first;
}

/// Paths from [root], skipping localization files, which are generated.
List<String> _dartFiles(Directory root, String directory) {
  final parent = Directory('${root.path}/$directory');
  if (!parent.existsSync()) return const [];
  return parent
      .listSync(recursive: true)
      .whereType<File>()
      .map((file) => file.path.substring(root.path.length + 1))
      .where((path) => path.endsWith('.dart'))
      .where((path) => !path.startsWith('lib/l10n/'))
      .toList()
    ..sort();
}

List<String> _readLines(Directory root, String path) {
  return File('${root.path}/$path').readAsLinesSync();
}

void main() {
  final violations = checkProject(Directory.current);
  if (violations.isEmpty) return;

  stderr.writeln(violations.join('\n'));
  exitCode = 1;
}
