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

/// As [moving], with a phone that may ask for less motion along the way.
Widget asking(Widget child, {required bool lessMotion}) {
  return MaterialApp(
    theme: buildTheme(),
    builder: (context, app) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: lessMotion),
      child: app ?? const SizedBox.shrink(),
    ),
    home: Scaffold(body: child),
  );
}

/// How far the envelope has fallen, and how small it has grown.
Transform envelopeMove(WidgetTester tester) {
  return tester.widget<Transform>(
    find
        .ancestor(
          of: find.byType(EnvelopeBack),
          matching: find.byType(Transform),
        )
        .first,
  );
}

/// Whether the envelope, and the ballot in it, show at all.
double envelopeOpacity(WidgetTester tester) {
  return tester
      .widget<Opacity>(
        find
            .ancestor(
              of: find.byType(EnvelopeBack),
              matching: find.byType(Opacity),
            )
            .first,
      )
      .opacity;
}

/// The parts of the envelope in the order they are drawn, the last on top.
List<Type> envelopeLayers(WidgetTester tester) {
  return [
    for (final widget in tester.widgetList(
      find.byWidgetPredicate(
        (widget) => widget is EnvelopeFlap || widget is EnvelopeFront,
      ),
    ))
      widget.runtimeType,
  ];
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

  testWidgets('the phone shakes on the very frame the envelope lands', (
    tester,
  ) async {
    await tester.pumpWidget(moving(const BallotCeremony(name: 'Alix Moreau')));

    // Frame by frame, a millisecond apart, until the ceremony is over.
    final moves = <Matrix4>[];
    final shakesSeen = <int>[];
    while (tester.binding.hasScheduledFrame) {
      await tester.pump(const Duration(milliseconds: 1));
      moves.add(envelopeMove(tester).transform);
      shakesSeen.add(shakes.length);
    }

    final landed = moves.indexWhere((move) => move == moves.last);
    expect(landed, greaterThan(0));
    expect(shakesSeen[landed - 1], 0);
    expect(shakesSeen[landed], 1);
    expect(shakes.first.arguments, 'HapticFeedbackType.mediumImpact');
    expect(shakes.map((call) => call.arguments), [
      'HapticFeedbackType.mediumImpact',
      'HapticFeedbackType.heavyImpact',
    ]);
  });

  testWidgets('the flap is drawn once, behind the ballot, then over it', (
    tester,
  ) async {
    await tester.pumpWidget(moving(const BallotCeremony(name: 'Alix Moreau')));
    expect(envelopeLayers(tester), [EnvelopeFlap, EnvelopeFront]);

    while (tester.binding.hasScheduledFrame) {
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.byType(EnvelopeFlap), findsOneWidget);
    }

    expect(envelopeLayers(tester), [EnvelopeFront, EnvelopeFlap]);
  });

  testWidgets('the envelope stays hidden until the ballot moves', (
    tester,
  ) async {
    await tester.pumpWidget(moving(const BallotCeremony(name: 'Alix Moreau')));
    expect(envelopeOpacity(tester), 0);

    await tester.pump(const Duration(milliseconds: 400));
    expect(envelopeOpacity(tester), 1);

    await tester.pumpAndSettle();
    expect(envelopeOpacity(tester), 1);
  });

  testWidgets('a ceremony started plays on when less motion is asked', (
    tester,
  ) async {
    await tester.pumpWidget(
      asking(const BallotCeremony(name: 'Alix Moreau'), lessMotion: false),
    );
    await tester.pump(const Duration(milliseconds: 400));

    await tester.pumpWidget(
      asking(const BallotCeremony(name: 'Alix Moreau'), lessMotion: true),
    );
    await tester.pump();

    expect(stampOpacity(tester), 0);
    await tester.pumpAndSettle();
    expect(stampOpacity(tester), 1);
    expect(shakes, hasLength(2));
  });

  testWidgets('leaving in the middle stops the ceremony cleanly', (
    tester,
  ) async {
    await tester.pumpWidget(moving(const BallotCeremony(name: 'Alix Moreau')));
    await tester.pump(const Duration(milliseconds: 400));

    await tester.pumpWidget(moving(const SizedBox.shrink()));

    expect(tester.takeException(), isNull);
    expect(find.byType(BallotCeremony), findsNothing);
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
