import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/ui/core/candidate_looks.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/portrait.dart';
import 'package:votidien/ui/core/race_row.dart';
import 'package:votidien/ui/core/race_zone.dart';
import 'package:votidien/ui/core/theme.dart';

import '../../helpers/fixtures.dart';

/// A plain look and a striped one, from the published order.
final CandidateLook plain = lookAt(6);
final CandidateLook striped = lookAt(14);

void main() {
  final name = find.text(alix.name);

  Future<void> show(
    WidgetTester tester, {
    required double width,
    required CandidateLook look,
    required double fill,
    Candidate? person,
    String? label,
    RaceSizes sizes = const RaceSizes(),
  }) {
    final row = Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: width,
        height: sizes.row,
        child: RaceRow(
          name: label ?? alix.name,
          candidate: person,
          look: look,
          share: 500,
          fill: fill,
          sizes: sizes,
        ),
      ),
    );
    return tester.pumpWidget(themed(Scaffold(body: row)));
  }

  Future<void> showAlix(
    WidgetTester tester, {
    required double width,
    required CandidateLook look,
    required double fill,
  }) {
    return show(
      tester,
      width: width,
      look: look,
      fill: fill,
      person: alix,
    );
  }

  double left(WidgetTester tester, Finder finder) {
    return tester.getTopLeft(finder).dx -
        tester.getTopLeft(find.byType(RaceRow)).dx;
  }

  double barLength(WidgetTester tester) {
    return tester.getSize(find.byType(LookBar)).width;
  }

  /// The name lies on the bar, before its end.
  bool inBar(WidgetTester tester) {
    return tester.getTopRight(name).dx <=
        tester.getTopRight(find.byType(LookBar)).dx;
  }

  /// The name sits after the share, past the end of the bar.
  bool afterShare(WidgetTester tester) {
    return left(tester, name) >
        tester.getTopRight(find.text(percentText(500))).dx -
            tester.getTopLeft(find.byType(RaceRow)).dx;
  }

  Finder whiteLabel() {
    return find.ancestor(of: name, matching: find.byType(DecoratedBox));
  }

  testWidgets('shows the share and the photo at the tip of the bar', (
    tester,
  ) async {
    await showAlix(tester, width: 400, look: plain, fill: 0.5);

    expect(find.text(percentText(500)), findsOneWidget);
    expect(find.byType(Portrait), findsOneWidget);
    expect(find.byIcon(Icons.how_to_vote_outlined), findsNothing);
    expect(name, findsOneWidget);
  });

  testWidgets('the blank vote has a ballot box for a photo', (tester) async {
    await show(
      tester,
      width: 400,
      look: blankLook,
      fill: 0.5,
      label: 'Vote blanc',
    );

    expect(find.byIcon(Icons.how_to_vote_outlined), findsOneWidget);
    expect(find.byType(Portrait), findsNothing);
    expect(find.text('Vote blanc'), findsOneWidget);
  });

  testWidgets('a long plain bar holds the name, in the colour that reads '
      'best', (tester) async {
    // Room is left after the share too: the bar is still preferred.
    await showAlix(tester, width: 800, look: plain, fill: 0.5);

    expect(name, findsOneWidget);
    expect(inBar(tester), isTrue);
    expect(whiteLabel(), findsNothing);
    expect(tester.widget<Text>(name).style?.color, plain.ink);
  });

  testWidgets('a short bar puts the name after the share', (tester) async {
    await showAlix(tester, width: 400, look: plain, fill: 0.1);

    expect(name, findsOneWidget);
    expect(afterShare(tester), isTrue);
    expect(whiteLabel(), findsNothing);
    expect(tester.widget<Text>(name).style?.color, baroBlue);
  });

  testWidgets('on stripes, the name goes after the share when it fits', (
    tester,
  ) async {
    await showAlix(tester, width: 800, look: striped, fill: 0.5);

    expect(name, findsOneWidget);
    expect(afterShare(tester), isTrue);
    expect(whiteLabel(), findsNothing);
  });

  testWidgets('on stripes, a long bar puts the name on a white label', (
    tester,
  ) async {
    await showAlix(tester, width: 300, look: striped, fill: 1);

    expect(name, findsOneWidget);
    expect(inBar(tester), isTrue);
    final label = tester.widget<DecoratedBox>(whiteLabel());
    expect((label.decoration as BoxDecoration).color, baroWhite);
    expect(tester.widget<Text>(name).style?.color, baroBlue);
  });

  testWidgets('a bar exactly long enough for the name, its margins and half '
      'the photo holds it', (tester) async {
    // Measured on a roomy bar: the margin before the name, half the photo,
    // and what the row keeps beside a full bar.
    await showAlix(tester, width: 400, look: plain, fill: 1);
    final margin = left(tester, name);
    final nameWidth = tester.getSize(name).width;
    final photo = find
        .ancestor(
          of: find.byType(Portrait),
          matching: find.byType(DecoratedBox),
        )
        .first;
    final halfPhoto = barLength(tester) - left(tester, photo);
    final beside = 400 - barLength(tester);
    final exact = nameWidth + 2 * margin + halfPhoto + beside;

    await showAlix(tester, width: exact, look: plain, fill: 1);
    expect(inBar(tester), isTrue);

    await showAlix(
      tester,
      width: exact - 1,
      look: plain,
      fill: 1,
    );
    expect(afterShare(tester), isTrue);
  });

  testWidgets('on stripes, exactly enough room after the share takes the '
      'name', (tester) async {
    const fill = 0.5;
    await showAlix(
      tester,
      width: 800,
      look: striped,
      fill: fill,
    );
    final nameWidth = tester.getSize(name).width;
    final spare = 800 - left(tester, name) - nameWidth;
    // The bar takes its fill of what the row loses, the room after the rest.
    final exact = 800 - spare / (1 - fill);

    await showAlix(
      tester,
      width: exact,
      look: striped,
      fill: fill,
    );
    expect(afterShare(tester), isTrue);
    expect(whiteLabel(), findsNothing);

    await showAlix(
      tester,
      width: exact - 2,
      look: striped,
      fill: fill,
    );
    expect(inBar(tester), isTrue);
    expect(whiteLabel(), findsOneWidget);
  });

  testWidgets('lets go of what it measured the names with', (tester) async {
    final created = <Object>{};
    final disposed = <Object>{};
    void track(ObjectEvent event) {
      if (event.object is! TextPainter) return;
      switch (event) {
        case ObjectCreated():
          created.add(event.object);
        case ObjectDisposed():
          disposed.add(event.object);
      }
    }

    FlutterMemoryAllocations.instance.addListener(track);
    addTearDown(() => FlutterMemoryAllocations.instance.removeListener(track));

    await showAlix(tester, width: 400, look: plain, fill: 0.5);
    await tester.pumpWidget(const SizedBox());

    expect(created, isNotEmpty);
    expect(created.difference(disposed), isEmpty);
  });

  group('with every name over its bar', () {
    const above = RaceSizes(
      barLine: 50,
      value: 90,
      nameLine: 20,
      namesAbove: true,
    );

    testWidgets('the name has a line of its own, whole, over the bar', (
      tester,
    ) async {
      for (final fill in [0.1, 0.5, 1.0]) {
        await show(
          tester,
          width: 400,
          look: plain,
          fill: fill,
          person: alix,
          sizes: above,
        );

        expect(name, findsOneWidget);
        expect(
          tester.getBottomLeft(name).dy,
          lessThanOrEqualTo(tester.getTopLeft(find.byType(LookBar)).dy),
        );
        expect(left(tester, name), 0);
      }
    });

    testWidgets('the bar, the photo and the share grow with their line', (
      tester,
    ) async {
      await show(
        tester,
        width: 400,
        look: plain,
        fill: 0.5,
        person: alix,
        sizes: above,
      );

      expect(tester.getSize(find.byType(LookBar)).height, 44);
      expect(tester.getSize(find.byType(Portrait)).width, 44);
      final line = tester.getTopLeft(find.byType(RaceRow)).dy + 20;
      expect(
        tester.getCenter(find.text(percentText(500))).dy,
        closeTo(line + 25, 1),
      );
    });

    testWidgets('a name wider than the line shrinks rather than breaks', (
      tester,
    ) async {
      await show(
        tester,
        width: 100,
        look: plain,
        fill: 0.5,
        label: 'Jean-Baptiste de La Rochefoucauld',
        sizes: above,
      );

      final drawn = tester.getRect(
        find.text('Jean-Baptiste de La Rochefoucauld'),
      );
      expect(drawn.width, lessThanOrEqualTo(100));
      expect(drawn.height, lessThanOrEqualTo(20));
    });

    testWidgets('the ballot box of the blank vote grows like a photo', (
      tester,
    ) async {
      await show(
        tester,
        width: 400,
        look: blankLook,
        fill: 0.5,
        label: 'Vote blanc',
        sizes: above,
      );

      final box = find.ancestor(
        of: find.byIcon(Icons.how_to_vote_outlined),
        matching: find.byType(SizedBox),
      );
      expect(tester.getSize(box.first).width, 44);
      expect(
        tester.widget<Icon>(find.byIcon(Icons.how_to_vote_outlined)).size,
        closeTo(44 / 28 * 16, 1e-9),
      );
    });
  });
}
