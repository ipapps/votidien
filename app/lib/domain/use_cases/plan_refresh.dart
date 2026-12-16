import 'dart:math';

/// A wait in seconds, and the random spread added to it, so that the screens
/// do not all arrive in the same second.
typedef Wait = ({int seconds, int spread});

/// When a screen reads the public files again.
class RefreshRhythm {
  const RefreshRhythm({
    required this.regular,
    required this.closing,
    required this.waiting,
  });

  /// The rhythm of the participation file.
  final Wait regular;

  /// After the closing time, until the closing shows in the files.
  final Wait closing;

  /// While a closing is awaited: the screen says the count is under way, so
  /// the wait must stay short.
  final Wait waiting;

  /// The next read after one made at [now]. [deadline] is the closing of the
  /// open round. [resultsDue] says that the files name a closure whose
  /// results are not there yet.
  DateTime next({
    required DateTime now,
    required DateTime? deadline,
    required bool resultsDue,
    required Random random,
  }) {
    if (resultsDue || (deadline != null && !deadline.isAfter(now))) {
      return _after(now, waiting, random);
    }
    final regularRead = _after(now, regular, random);
    if (deadline == null || deadline.isAfter(regularRead)) return regularRead;
    return _after(deadline, closing, random);
  }

  /// The next read after one that failed at [now].
  DateTime retry(DateTime now, Random random) => _after(now, regular, random);

  static DateTime _after(DateTime moment, Wait wait, Random random) {
    final delay = wait.seconds + random.nextInt(wait.spread);
    return moment.add(Duration(seconds: delay));
  }
}
