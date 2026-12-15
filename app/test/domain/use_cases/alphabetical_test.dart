import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/use_cases/alphabetical.dart';

import '../../helpers/fixtures.dart';

void main() {
  List<String> namesInOrder(List<String> names) {
    final candidates = [
      for (final (index, name) in names.indexed)
        candidate('c$index', name: name),
    ];
    return [for (final candidate in alphabetical(candidates)) candidate.name];
  }

  test('sorts by family name, then by first name', () {
    expect(
      namesInOrder(['Basile Renard', 'Alix Moreau', 'Camille Aubert']),
      ['Camille Aubert', 'Alix Moreau', 'Basile Renard'],
    );
    expect(namesInOrder(['Zoé Martin', 'Anne Martin']), [
      'Anne Martin',
      'Zoé Martin',
    ]);
  });

  test('a particle does not count, the rest of the family name does', () {
    expect(
      namesInOrder(['Dominique de Villepin', 'Marine Le Pen', 'Anne Durand']),
      ['Anne Durand', 'Marine Le Pen', 'Dominique de Villepin'],
    );
    expect(sortKey("Jean d'Ormesson"), 'ormesson jean');
    expect(sortKey('Jean d’Ormesson'), 'ormesson jean');
  });

  test('a family name that is only a particle stays whole', () {
    expect(sortKey("Jean d'"), "d' jean");
  });

  test('accents and case do not count', () {
    expect(namesInOrder(['Lou Ébrard', 'Max Dupont', 'Léa Faure']), [
      'Max Dupont',
      'Lou Ébrard',
      'Léa Faure',
    ]);
    expect(sortKey('Chloé Lœuvre'), 'loeuvre chloe');
  });

  test('a single word is a family name', () {
    expect(sortKey('Zorro'), 'zorro');
    expect(sortKey('Ann de'), 'de ann');
  });

  test('the same name keeps a stable order', () {
    final first = candidate('a', name: 'Alix Moreau');
    final second = candidate('b', name: 'Alix Moreau');

    expect(alphabetical([second, first]), [first, second]);
  });
}
