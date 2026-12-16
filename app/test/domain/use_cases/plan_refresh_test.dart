import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/use_cases/plan_refresh.dart';

import '../../helpers/fixtures.dart';

void main() {
  const rhythm = RefreshRhythm(
    regular: (seconds: 30, spread: 10),
    closing: (seconds: 7, spread: 4),
    waiting: (seconds: 3, spread: 3),
  );
  final now = DateTime.utc(2027, 1, 12, 9);

  DateTime next({
    DateTime? deadline,
    bool resultsDue = false,
    bool last = false,
  }) {
    return rhythm.next(
      now: now,
      deadline: deadline,
      resultsDue: resultsDue,
      random: last ? LastRandom() : ZeroRandom(),
    );
  }

  DateTime later(int seconds) => now.add(Duration(seconds: seconds));

  test('reads again at the rhythm of the participation file', () {
    expect(next(), later(30));
    expect(next(last: true), later(39));
  });

  test('a closing far away keeps the regular rhythm', () {
    expect(next(deadline: later(40)), later(30));
  });

  test('a closing before the next read is met just after its time', () {
    expect(next(deadline: later(30)), later(37));
    expect(next(deadline: later(30), last: true), later(40));
  });

  test('a closing that is past looks again soon', () {
    expect(next(deadline: now), later(3));
    expect(next(deadline: now, last: true), later(5));
  });

  test('results still on their way are looked for soon', () {
    expect(next(resultsDue: true), later(3));
    expect(next(deadline: later(600), resultsDue: true), later(3));
  });

  test('a failed read is tried again at the regular rhythm', () {
    expect(rhythm.retry(now, ZeroRandom()), later(30));
    expect(rhythm.retry(now, LastRandom()), later(39));
  });
}
