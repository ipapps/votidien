import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/race_timeline.dart';
import 'package:votidien/ui/core/theme.dart';

/// Without the still animations of `themed`, as on a phone that allows motion.
Widget moving(Widget child) {
  return MaterialApp(
    theme: buildTheme(),
    home: Scaffold(body: child),
  );
}

const sunday = TimelineDay(day: '2027-01-10', voters: 1);
const monday = TimelineDay(day: '2027-01-11', voters: 3);
const tuesday = TimelineDay(day: '2027-01-12', voters: 5);

/// The evening drawn under the controls, as the builder receives it.
Widget timeline(List<TimelineDay> days) {
  return moving(
    RaceTimeline(
      days: days,
      builder: (context, at) => Text('soir ${at.from}-${at.to}'),
    ),
  );
}

Finder get slider => find.byType(Slider);

double sliderValue(WidgetTester tester) {
  return tester.widget<Slider>(slider).value;
}

/// Drags the progress bar back to the first evening.
Future<void> backToStart(WidgetTester tester) async {
  await tester.drag(slider, Offset(-tester.getSize(slider).width, 0));
  await tester.pumpAndSettle();
}

void main() {
  group('replayDuration', () {
    test('paces the evenings, up to fifteen seconds', () {
      expect(replayDuration(1), const Duration(milliseconds: 900));
      expect(replayDuration(2), const Duration(milliseconds: 900));
      expect(replayDuration(14), const Duration(milliseconds: 11700));
      expect(replayDuration(17), const Duration(milliseconds: 14400));
      expect(replayDuration(18), const Duration(seconds: 15));
      expect(replayDuration(400), const Duration(seconds: 15));
    });
  });

  group('TimelineAt', () {
    test('stands between two evenings', () {
      final at = TimelineAt.of(0.25, 3);

      expect((at.from, at.to, at.progress), (0, 1, 0.25));
    });

    test('on the last evening, arrives from the one before', () {
      final at = TimelineAt.of(2, 3);

      expect((at.from, at.to, at.progress), (1, 2, 1.0));
    });

    test('a single evening goes nowhere', () {
      final at = TimelineAt.of(0, 1);

      expect((at.from, at.to, at.progress), (0, 0, 0.0));
    });

    test('names the nearest evening, the next one from halfway', () {
      expect(const TimelineAt(from: 0, to: 1, progress: 0.4).nearest, 0);
      expect(const TimelineAt(from: 0, to: 1, progress: 0.5).nearest, 1);
    });
  });

  group('RaceTimeline', () {
    testWidgets('opens on the last evening, ready to start again', (
      tester,
    ) async {
      await tester.pumpWidget(timeline(const [sunday, monday]));

      expect(find.text('lundi 11 janvier'), findsOneWidget);
      expect(find.text('soir 0-1'), findsOneWidget);
      expect(find.byTooltip('Relancer'), findsOneWidget);
      expect(sliderValue(tester), 1);
    });

    testWidgets('plays the evenings from the first, then stops on the last', (
      tester,
    ) async {
      await tester.pumpWidget(timeline(const [sunday, monday]));

      await tester.tap(find.byTooltip('Relancer'));
      await tester.pump();
      expect(find.text('dimanche 10 janvier'), findsOneWidget);
      expect(find.byTooltip('Pause'), findsOneWidget);

      await tester.pumpAndSettle();
      expect(find.text('lundi 11 janvier'), findsOneWidget);
      expect(find.byTooltip('Relancer'), findsOneWidget);
    });

    testWidgets('a pause holds the evening, and play goes on from there', (
      tester,
    ) async {
      await tester.pumpWidget(timeline(const [sunday, monday]));
      await tester.tap(find.byTooltip('Relancer'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.byTooltip('Pause'));
      await tester.pump();
      final held = sliderValue(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(sliderValue(tester), held);
      expect(find.byTooltip('Lecture'), findsOneWidget);

      await tester.tap(find.byTooltip('Lecture'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(sliderValue(tester), greaterThan(held));
      expect(find.byTooltip('Pause'), findsOneWidget);

      await tester.pumpAndSettle();
      expect(find.text('lundi 11 janvier'), findsOneWidget);
    });

    testWidgets('the progress bar goes to an evening', (tester) async {
      await tester.pumpWidget(timeline(const [sunday, monday]));

      await backToStart(tester);

      expect(find.text('dimanche 10 janvier'), findsOneWidget);
      expect(find.text('soir 0-1'), findsOneWidget);
      expect(sliderValue(tester), 0);
      expect(find.byTooltip('Lecture'), findsOneWidget);
    });

    testWidgets('a released progress bar lands on the nearest evening', (
      tester,
    ) async {
      await tester.pumpWidget(timeline(const [sunday, monday, tuesday]));

      // From the middle of the bar, a little to the left.
      await tester.drag(slider, Offset(-tester.getSize(slider).width / 20, 0));
      await tester.pumpAndSettle();

      expect(sliderValue(tester), 0.5);
      expect(find.text('lundi 11 janvier'), findsOneWidget);
    });

    testWidgets('names the evening of the progress bar', (tester) async {
      await tester.pumpWidget(timeline(const [sunday, monday, tuesday]));

      final callback = tester.widget<Slider>(slider).semanticFormatterCallback;
      expect(callback?.call(0), 'dimanche 10 janvier');
      expect(callback?.call(0.5), 'lundi 11 janvier');
      expect(callback?.call(1), 'mardi 12 janvier');
    });

    testWidgets('a single evening has nothing to play', (tester) async {
      await tester.pumpWidget(timeline(const [monday]));

      expect(find.text('lundi 11 janvier'), findsOneWidget);
      expect(find.text('soir 0-0'), findsOneWidget);
      expect(slider, findsNothing);
      expect(find.byType(IconButton), findsNothing);
    });

    testWidgets('without evenings, it shows nothing', (tester) async {
      await tester.pumpWidget(timeline(const []));

      expect(find.byType(Text), findsNothing);
    });

    testWidgets('counts the voters of the evening', (tester) async {
      await tester.pumpWidget(timeline(const [sunday, monday]));

      expect(find.byType(VotersCount), findsOneWidget);
      expect(tester.widget<VotersCount>(find.byType(VotersCount)).voters, 3);
    });

    testWidgets('an evening without voters shows no count', (tester) async {
      await tester.pumpWidget(
        timeline(const [
          TimelineDay(day: '2027-01-10'),
          TimelineDay(day: '2027-01-11'),
        ]),
      );

      expect(find.text('lundi 11 janvier'), findsOneWidget);
      expect(find.byType(VotersCount), findsNothing);
    });

    testWidgets('the same evenings again leave the replay where it stands', (
      tester,
    ) async {
      await tester.pumpWidget(timeline(const [sunday, monday]));
      await backToStart(tester);

      await tester.pumpWidget(timeline(List.of(const [sunday, monday])));
      await tester.pump();

      expect(find.text('dimanche 10 janvier'), findsOneWidget);
    });

    testWidgets('one more evening shows the last at once', (tester) async {
      await tester.pumpWidget(timeline(const [sunday, tuesday]));
      await backToStart(tester);

      await tester.pumpWidget(timeline(const [sunday, monday, tuesday]));
      await tester.pump();

      expect(find.text('mardi 12 janvier'), findsOneWidget);
      expect(find.byTooltip('Relancer'), findsOneWidget);
    });

    testWidgets('another evening in place of the last shows at once', (
      tester,
    ) async {
      await tester.pumpWidget(timeline(const [sunday, monday]));
      await backToStart(tester);

      await tester.pumpWidget(timeline(const [monday, tuesday]));
      await tester.pump();

      expect(find.text('mardi 12 janvier'), findsOneWidget);
    });

    testWidgets('leaves no replay running behind its screen', (tester) async {
      await tester.pumpWidget(timeline(const [sunday, monday]));
      await tester.tap(find.byTooltip('Relancer'));
      await tester.pump();

      await tester.pumpWidget(const SizedBox());

      expect(tester.takeException(), isNull);
    });
  });

  group('VotersCount', () {
    Future<void> count(WidgetTester tester, int voters) {
      return tester.pumpWidget(
        moving(Center(child: VotersCount(voters: voters))),
      );
    }

    testWidgets('one voter is a single votant', (tester) async {
      await count(tester, 1);

      expect(find.text('1'), findsOneWidget);
      expect(find.bySemanticsLabel('1 votant'), findsOneWidget);
    });

    testWidgets('more voters are votants', (tester) async {
      await count(tester, 2);

      expect(find.bySemanticsLabel('2 votants'), findsOneWidget);
    });

    testWidgets('a large count is short to see, whole to hear', (
      tester,
    ) async {
      await count(tester, 12345);

      expect(find.text(shortCountText(12345)), findsOneWidget);
      expect(find.byIcon(Icons.person), findsOneWidget);
      expect(
        find.bySemanticsLabel('${thousandsText(12345)} votants'),
        findsOneWidget,
      );
    });
  });
}
