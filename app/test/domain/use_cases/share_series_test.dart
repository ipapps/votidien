import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/domain/use_cases/share_series.dart';

RoundResult _round(int number, Map<String, int> shares) {
  return RoundResult(
    round: number,
    voters: 0,
    ranking: [
      for (final MapEntry(key: id, value: share) in shares.entries)
        Place(candidateId: id, votes: share, shareTenths: share),
    ],
  );
}

DayResult _day(String day, List<RoundResult> rounds) {
  return DayResult(day: day, winnerId: null, rounds: rounds);
}

void main() {
  group('history', () {
    test('has no line without a first round', () {
      expect(historySeries(const []), isEmpty);
      expect(
        historySeries([
          _day('d', [
            _round(2, {'a': 1}),
          ]),
        ]),
        isEmpty,
      );
    });

    test('follows the candidates of the last day', () {
      final series = historySeries([
        _day('d1', [
          _round(1, {'a': 300, 'b': 200}),
        ]),
        _day('d2', [
          _round(1, {'b': 400, 'c': 300}),
        ]),
      ]);

      expect(series, const [
        ShareSeries(candidateId: 'b', shares: [200, 400]),
        ShareSeries(candidateId: 'c', shares: [0, 300]),
      ]);
    });

    test('a day without a first round leaves a gap', () {
      final series = historySeries([
        _day('d1', [
          _round(1, {'a': 300}),
        ]),
        _day('d2', const []),
        _day('d3', [
          _round(1, {'a': 500}),
        ]),
      ]);

      expect(series.single.shares, [300, null, 500]);
    });

    test('keeps five lines at most', () {
      final series = historySeries([
        _day('d', [
          _round(1, {for (final id in 'abcdefg'.split('')) id: 100}),
        ]),
      ]);

      expect(series.map((line) => line.candidateId), 'abcde'.split(''));
    });
  });

  test('a line differs by its candidate and by its shares', () {
    const line = ShareSeries(candidateId: 'a', shares: [1, null]);

    expect(line, const ShareSeries(candidateId: 'a', shares: [1, null]));
    expect(
      const [
        ShareSeries(candidateId: 'b', shares: [1, null]),
        ShareSeries(candidateId: 'a', shares: [1, 2]),
      ],
      everyElement(isNot(line)),
    );
  });
}
