import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/ballot_ceremony.dart';
import 'package:votidien/ui/core/ceremony_parts.dart';
import 'package:votidien/ui/core/theme.dart';

import '../../helpers/fixtures.dart';

/// Without the still animations of `themed`, as on a phone that allows motion.
Widget moving(Widget child) {
  return MaterialApp(
    theme: buildTheme(),
    home: Scaffold(body: child),
  );
}

double stampOpacity(WidgetTester tester) {
  final fade = tester.widget<Opacity>(
    find
        .ancestor(
          of: find.byType(CeremonyStamp),
          matching: find.byType(Opacity),
        )
        .first,
  );
  return fade.opacity;
}

void main() {
  late List<MethodCall> shakes;

  setUp(() {
    shakes = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') shakes.add(call);
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  testWidgets('the ballot carries the name, then « A voté » is stamped', (
    tester,
  ) async {
    await tester.pumpWidget(moving(const BallotCeremony(name: 'Alix Moreau')));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Alix'), findsOneWidget);
    expect(find.text('Moreau'), findsOneWidget);
    expect(stampOpacity(tester), 0);

    await tester.pumpAndSettle();
    expect(stampOpacity(tester), 1);
  });

  testWidgets('a played ceremony shakes the phone twice', (tester) async {
    await tester.pumpWidget(moving(const BallotCeremony(name: 'Alix Moreau')));

    await tester.pumpAndSettle();

    expect(shakes.map((call) => call.arguments), [
      'HapticFeedbackType.mediumImpact',
      'HapticFeedbackType.heavyImpact',
    ]);
  });

  testWidgets('a tap skips to the stamp, without a shake', (tester) async {
    await tester.pumpWidget(moving(const BallotCeremony(name: 'Alix Moreau')));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.byType(BallotCeremony));
    await tester.pump();

    expect(stampOpacity(tester), 1);
    await tester.pumpAndSettle();
    expect(shakes, isEmpty);
  });

  testWidgets('less motion shows the stamp at once', (tester) async {
    await tester.pumpWidget(
      themed(const Scaffold(body: BallotCeremony(name: 'Alix Moreau'))),
    );

    expect(stampOpacity(tester), 1);
    expect(shakes, isEmpty);
  });

  testWidgets('a blank vote has a blank ballot', (tester) async {
    await tester.pumpWidget(moving(const BallotCeremony(name: null)));
    await tester.pump(const Duration(milliseconds: 400));

    final ballot = tester.widget<CeremonyBallot>(find.byType(CeremonyBallot));
    expect(ballot.name, isNull);
    expect(
      find.descendant(
        of: find.byType(CeremonyBallot),
        matching: find.byType(Text),
      ),
      findsNothing,
    );
    await tester.pumpAndSettle();
  });

  testWidgets('the envelope and the box are never drawn or cut again', (
    tester,
  ) async {
    await tester.pumpWidget(moving(const BallotCeremony(name: 'Alix Moreau')));
    await tester.pump(const Duration(milliseconds: 400));

    Iterable<T> inCeremony<T extends Widget>() => tester.widgetList<T>(
      find.descendant(
        of: find.byType(BallotCeremony),
        matching: find.byType(T),
      ),
    );
    final painters = [
      for (final paint in inCeremony<CustomPaint>()) ?paint.painter,
    ];
    final clippers = [for (final clip in inCeremony<ClipRect>()) ?clip.clipper];
    expect(painters, isNotEmpty);
    expect(clippers, isNotEmpty);
    for (final painter in painters) {
      expect(painter.shouldRepaint(painter), isFalse);
    }
    for (final clipper in clippers) {
      expect(clipper.shouldReclip(clipper), isFalse);
    }
    await tester.pumpAndSettle();
  });

  testWidgets('a screen reader hears « A voté »', (tester) async {
    await tester.pumpWidget(
      themed(const Scaffold(body: BallotCeremony(name: 'Alix Moreau'))),
    );

    expect(find.bySemanticsLabel('A voté'), findsOneWidget);
  });
}
