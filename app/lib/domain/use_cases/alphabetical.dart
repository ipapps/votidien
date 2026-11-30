import 'package:votidien/domain/models/candidate.dart';

/// The particles a directory leaves out: « de Villepin » sits under V.
const _particles = ['de ', "d'", 'd’'];

const _plainLetters = {
  'à': 'a',
  'â': 'a',
  'ä': 'a',
  'ç': 'c',
  'é': 'e',
  'è': 'e',
  'ê': 'e',
  'ë': 'e',
  'î': 'i',
  'ï': 'i',
  'ô': 'o',
  'ö': 'o',
  'ù': 'u',
  'û': 'u',
  'ü': 'u',
  'ÿ': 'y',
  'œ': 'oe',
  'æ': 'ae',
};

/// The candidates of a directory: by family name, then by first name, as a
/// French reader looks for them, whatever the accents and the case. The family
/// name is what follows the first word, as on the two lines of the ballot.
List<Candidate> alphabetical(Iterable<Candidate> candidates) {
  int byName(Candidate a, Candidate b) {
    final byKey = sortKey(a.name).compareTo(sortKey(b.name));
    return byKey != 0 ? byKey : a.id.compareTo(b.id);
  }

  return [...candidates]..sort(byName);
}

/// « Dominique de Villepin » gives « villepin dominique ».
String sortKey(String name) {
  final trimmed = name.trim();
  final space = trimmed.indexOf(' ');
  final (first, family) = space < 0
      ? ('', trimmed)
      : (trimmed.substring(0, space), trimmed.substring(space + 1).trim());
  return '${_plain(_withoutParticle(family))} ${_plain(first)}'.trim();
}

String _withoutParticle(String family) {
  for (final particle in _particles) {
    if (family.startsWith(particle) && family.length > particle.length) {
      return family.substring(particle.length).trim();
    }
  }
  return family;
}

String _plain(String text) {
  return text
      .toLowerCase()
      .split('')
      .map((letter) => _plainLetters[letter] ?? letter)
      .join();
}
