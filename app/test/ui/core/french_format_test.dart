import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/french_format.dart';

void main() {
  test('an hour is written the French way', () {
    expect(hourText('08:00'), '8h');
    expect(hourText('18:00'), '18h');
    expect(hourText('18:30'), '18h30');
    expect(hourText('midi'), 'midi');
    expect(votingHoursText('08:00', '18:00', '20:00'), '8h / 18h / 20h');
  });

  test('a count up to 9 999 is written whole, then in thousands', () {
    expect(shortCountText(0), '0');
    expect(shortCountText(1504), thousandsText(1504));
    expect(shortCountText(9999), thousandsText(9999));
    expect(shortCountText(10000), '10k');
    expect(shortCountText(12999), '12k');
    expect(shortCountText(250000), '250k');
  });

  test('a share keeps one decimal and a comma', () {
    expect(percentText(523), '52,3 %');
    expect(percentText(1000), '100,0 %');
    expect(percentText(7), '0,7 %');
  });

  test('a gap counts in points, in the singular under two', () {
    expect(pointsText(189), '18,9\u00A0points');
    expect(pointsText(20), '2,0\u00A0points');
    expect(pointsText(19), '1,9\u00A0point');
    expect(pointsText(0), '0,0\u00A0point');
  });

  test('a signed gap carries a plus or a true minus', () {
    expect(signedPointsText(42), '+4,2 points');
    expect(signedPointsText(-42), '−4,2 points');
    expect(signedPointsText(-5), '−0,5 point');
    expect(signedPointsText(0), '+0,0\u00A0point');
  });

  test('a signed number keeps its thousands', () {
    expect(signedText(34), '+34');
    expect(signedText(-1234), '−1 234');
    expect(signedText(0), '+0');
  });

  test('a count keeps the singular under two', () {
    expect(countText(0, 'soirée', 'soirées'), '0 soirée');
    expect(countText(1, 'soirée', 'soirées'), '1 soirée');
    expect(countText(2, 'soirée', 'soirées'), '2 soirées');
    expect(countText(1000, 'duel', 'duels'), '1 000 duels');
  });

  test('names are joined the French way', () {
    expect(namesText([]), '');
    expect(namesText(['Alix']), 'Alix');
    expect(namesText(['Alix', 'Basile']), 'Alix et Basile');
    expect(namesText(['Alix', 'Basile', 'Camille']), 'Alix, Basile et Camille');
  });

  test('thousands are split by narrow spaces', () {
    expect(thousandsText(0), '0');
    expect(thousandsText(999), '999');
    expect(thousandsText(1000), '1 000');
    expect(thousandsText(12345), '12 345');
    expect(thousandsText(1234567), '1 234 567');
  });

  test('voters follow the plural', () {
    expect(votersText(1), '1 votant');
    expect(votersText(2), '2 votants');
    expect(votersText(0), '0 votant');
  });

  test('a countdown shows hours, minutes and seconds', () {
    expect(
      countdownText(const Duration(hours: 3, minutes: 42, seconds: 18)),
      '03:42:18',
    );
    expect(countdownText(const Duration(hours: 12)), '12:00:00');
  });

  test('a countdown stops at zero', () {
    expect(countdownText(const Duration(seconds: -5)), '00:00:00');
  });

  test('rounds have their French names', () {
    expect(roundText(1), '1er tour');
    expect(roundText(2), '2nd tour');
  });

  test('a day reads in French', () {
    expect(weekdayText('2027-01-12'), 'mardi');
    expect(weekdayText('2027-01-17'), 'dimanche');
    expect(longDayText('2027-01-12'), 'mardi 12 janvier');
    expect(longDayText('2027-02-01'), 'lundi 1er février');
    expect(longDayText('2027-08-15'), 'dimanche 15 août');
    expect(longDayText('2027-12-25'), 'samedi 25 décembre');
  });

  test('an axis uses short days', () {
    expect(shortDayText('2027-01-02'), '02/01');
    expect(shortDayText('2027-12-25'), '25/12');
  });

  test('the blank votes are a share of the voters', () {
    expect(
      blankText(82, 1000),
      'Votes blancs\u00a0: ${percentText(82)} des votants',
    );
    expect(
      blankText(1, 3),
      'Votes blancs\u00a0: ${percentText(333)} des votants',
    );
    // Half a tenth rounds up.
    expect(
      blankText(1, 2000),
      'Votes blancs\u00a0: ${percentText(1)} des votants',
    );
    expect(
      blankText(0, 0),
      'Votes blancs\u00a0: ${percentText(0)} des votants',
    );
  });
}
