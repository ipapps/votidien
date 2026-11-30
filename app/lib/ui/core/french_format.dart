/// French typography, written by hand: these few formats do not justify the
/// locale data of a whole library.
const _noBreakSpace = ' ';
const _narrowNoBreakSpace = ' ';

const _weekdays = [
  'lundi',
  'mardi',
  'mercredi',
  'jeudi',
  'vendredi',
  'samedi',
  'dimanche',
];

const _months = [
  'janvier',
  'février',
  'mars',
  'avril',
  'mai',
  'juin',
  'juillet',
  'août',
  'septembre',
  'octobre',
  'novembre',
  'décembre',
];

/// 523 becomes « 52,3 % ».
String percentText(int shareTenths) {
  return '${shareTenths ~/ 10},${shareTenths % 10}$_noBreakSpace%';
}

/// A gap between two shares: 189 becomes « 18,9 points », 15 « 1,5 point ».
String pointsText(int tenths) {
  final unit = tenths < 20 ? 'point' : 'points';
  return '${tenths ~/ 10},${tenths % 10}$_noBreakSpace$unit';
}

/// 42 becomes « +4,2 points », -42 « −4,2 points », with a true minus sign.
String signedPointsText(int tenths) {
  return '${_sign(tenths)}${pointsText(tenths.abs())}';
}

/// 34 becomes « +34 », -1234 « −1 234 ».
String signedText(int number) {
  return '${_sign(number)}${thousandsText(number.abs())}';
}

String _sign(int number) => number < 0 ? '−' : '+';

/// « 1 soirée », « 2 soirées »: French keeps the singular under two.
String countText(int count, String one, String many) {
  return '${thousandsText(count)}$_noBreakSpace${count > 1 ? many : one}';
}

/// « Alix », « Alix et Basile », « Alix, Basile et Camille ».
String namesText(List<String> names) {
  if (names.length < 2) return names.join();
  final last = names.last;
  return '${names.take(names.length - 1).join(', ')} et $last';
}

/// « 8h », « 18h », « 18h30 » for a time written « 08:00 », « 18:30 ».
String hourText(String time) {
  return switch (time.split(':')) {
    [final hours, '00'] => '${int.tryParse(hours) ?? hours}h',
    [final hours, final minutes] => '${int.tryParse(hours) ?? hours}h$minutes',
    _ => time,
  };
}

/// « 8h / 18h / 20h »: the opening and the two closings of a day.
String votingHoursText(String opens, String firstCloses, String secondCloses) {
  return [opens, firstCloses, secondCloses].map(hourText).join(' / ');
}

/// A count kept short: « 2 770 » up to 9 999, then « 10k », « 12k »: the
/// thousands, never rounded up.
String shortCountText(int number) {
  return number < 10000 ? thousandsText(number) : '${number ~/ 1000}k';
}

/// 1234567 becomes « 1 234 567 ».
String thousandsText(int number) {
  final digits = number.toString();
  final buffer = StringBuffer();
  for (final (index, digit) in digits.split('').indexed) {
    final remaining = digits.length - index;
    if (index > 0 && remaining % 3 == 0) buffer.write(_narrowNoBreakSpace);
    buffer.write(digit);
  }
  return buffer.toString();
}

/// « 1 votant », « 2 votants ».
String votersText(int voters) {
  final noun = voters > 1 ? 'votants' : 'votant';
  return '${thousandsText(voters)}$_noBreakSpace$noun';
}

/// « 03:42:18 ». A deadline that has passed stays at zero.
String countdownText(Duration remaining) {
  final seconds = remaining.isNegative ? 0 : remaining.inSeconds;
  String pad(int value) => value.toString().padLeft(2, '0');
  final hours = pad(seconds ~/ 3600);
  final minutes = pad(seconds % 3600 ~/ 60);
  return '$hours:$minutes:${pad(seconds % 60)}';
}

/// « 1er » for the first round, « 2nd » for the second.
String roundText(int round) => round == 1 ? '1er tour' : '2nd tour';

/// « mardi », for a day written « 2027-01-12 ».
String weekdayText(String day) {
  return _weekdays[DateTime.parse(day).weekday - 1];
}

/// « mardi 12 janvier ».
String longDayText(String day) {
  final date = DateTime.parse(day);
  return '${_weekdays[date.weekday - 1]} ${dateText(date)}';
}

/// « 12 janvier », and « 1er janvier » for the first of a month.
String dateText(DateTime date) {
  final number = date.day == 1 ? '1er' : '${date.day}';
  return '$number ${_months[date.month - 1]}';
}

/// « 12/01 », for the axis of a chart.
String shortDayText(String day) {
  final date = DateTime.parse(day);
  String pad(int value) => value.toString().padLeft(2, '0');
  return '${pad(date.day)}/${pad(date.month)}';
}

/// « Votes blancs : 8,2 % des votants ».
String blankText(int blank, int voters) {
  final tenths = voters == 0 ? 0 : (blank * 1000 + voters ~/ 2) ~/ voters;
  return 'Votes blancs$_noBreakSpace: ${percentText(tenths)} des votants';
}
