import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/check_architecture.dart';

void main() {
  late Directory root;

  setUp(() => root = Directory.systemTemp.createTempSync('architecture'));
  tearDown(() => root.deleteSync(recursive: true));

  void write(String path, [String content = '']) {
    File('${root.path}/$path')
      ..createSync(recursive: true)
      ..writeAsStringSync(content);
  }

  String report() => checkProject(root).join('\n');

  test('accepts the project layout', () {
    write('lib/main.dart');
    write('lib/domain/models/candidate.dart');
    write('lib/data/models/candidate_api_model.dart');
    write(
      'lib/data/repositories/candidate_repository.dart',
      "import 'package:votidien/domain/models/candidate.dart';",
    );
    write('test/data/repositories/candidate_repository_test.dart');
    write(
      'lib/ui/features/votes/bloc/votes_bloc.dart',
      "import 'package:votidien/data/repositories/candidate_repository.dart';",
    );
    write('test/ui/features/votes/bloc/votes_bloc_test.dart');
    write(
      'lib/ui/features/votes/views/votes_page.dart',
      "import 'package:votidien/data/repositories/candidate_repository.dart';",
    );
    write('test/ui/features/votes/views/votes_page_test.dart');

    expect(report(), isEmpty);
  });

  test('rejects a file outside the layout', () {
    write('lib/utils/helpers.dart');

    expect(report(), contains('File outside the project layout'));
  });

  test('rejects a file above the size limit', () {
    write('lib/domain/models/big.dart', '\n' * 301);

    expect(report(), contains('the limit is 300'));
  });

  test('rejects flutter in the domain layer', () {
    write(
      'lib/domain/models/candidate.dart',
      "import 'package:flutter/material.dart';",
    );

    expect(report(), contains('domain layer must not import package:flutter/'));
  });

  test('rejects a service in a bloc', () {
    write(
      'lib/ui/features/votes/bloc/votes_event.dart',
      "import 'package:votidien/data/services/vote_api_client.dart';",
    );

    expect(report(), contains('bloc layer must not import lib/data/services/'));
  });

  test('rejects a bloc imported from another bloc', () {
    write(
      'lib/ui/features/votes/bloc/votes_event.dart',
      "import 'package:votidien/ui/features/auth/bloc/auth_event.dart';",
    );

    expect(report(), contains('bloc layer must not import lib/ui/'));
  });

  test('rejects a repository in a widget', () {
    write(
      'lib/ui/features/votes/views/vote_tile.dart',
      "import 'package:votidien/data/repositories/vote_repository.dart';",
    );

    expect(report(), contains('view layer must not import lib/data/'));
  });

  test('sees through relative imports', () {
    write(
      'lib/ui/core/banner.dart',
      "import '../../data/services/vote_api_client.dart';",
    );

    expect(report(), contains('view layer must not import lib/data/'));
  });

  test('rejects other state management in production code', () {
    write(
      'lib/ui/core/a.dart',
      'class A extends ChangeNotifier {}\n'
          'final count = ValueNotifier(0);\n'
          'class B extends Cubit<int> {}',
    );

    expect(
      report(),
      allOf(
        contains('ChangeNotifier is banned'),
        contains('ValueNotifier is banned'),
        contains('Cubit is banned'),
      ),
    );
  });

  test('allows comments that name a banned class', () {
    write(
      'lib/ui/core/a.dart',
      '// Replaces the ChangeNotifier from the docs.',
    );

    expect(report(), isEmpty);
  });

  test('rejects setState in a feature only', () {
    write('lib/ui/core/fade.dart', 'void f() => setState(() {});');
    write(
      'lib/ui/features/votes/views/vote_tile.dart',
      'void f() => setState(() {});',
    );

    final violations = checkProject(root);

    expect(violations, hasLength(1));
    expect(
      violations.single.path,
      'lib/ui/features/votes/views/vote_tile.dart',
    );
  });

  test('rejects banned packages in tests too', () {
    write('test/a_test.dart', "import 'package:mockito/mockito.dart';");

    expect(report(), contains('package:mockito is banned'));
  });

  test('rejects suppressed diagnostics in tests too', () {
    const word = 'ignore';
    write('lib/ui/core/a.dart', '// $word: unused_import');
    write('test/a_test.dart', '// ${word}_for_file: type=lint');

    expect(checkProject(root), hasLength(2));
  });

  test('requires a test for each bloc, page, repository and service', () {
    write('lib/ui/features/votes/bloc/votes_bloc.dart');
    write('lib/ui/features/votes/views/votes_page.dart');
    write('lib/data/repositories/vote_repository.dart');
    write('lib/data/services/vote_api_client.dart');

    expect(
      report(),
      allOf(
        contains('create test/ui/features/votes/bloc/votes_bloc_test.dart'),
        contains('create test/ui/features/votes/views/votes_page_test.dart'),
        contains('create test/data/repositories/vote_repository_test.dart'),
        contains('create test/data/services/vote_api_client_test.dart'),
      ),
    );
  });
}
