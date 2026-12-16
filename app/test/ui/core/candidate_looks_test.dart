import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/candidate_looks.dart';
import 'package:votidien/ui/core/theme.dart';

import '../../helpers/fixtures.dart';

void main() {
  group('the looks', () {
    test('give 21 different looks to 21 places', () {
      final looks = [for (var place = 0; place < 21; place++) lookAt(place)];

      final pairs = {for (final look in looks) (look.hue, look.fill)};
      expect(pairs, hasLength(21));
    });

    test('run through seven hues, then light, then striped', () {
      expect(lookAt(0).fill, LookFill.plain);
      expect(lookAt(6).fill, LookFill.plain);
      expect(lookAt(7).fill, LookFill.light);
      expect(lookAt(7).hue, lookAt(0).hue);
      expect(lookAt(14).fill, LookFill.striped);
      expect(lookAt(21).fill, LookFill.plain);
    });

    test('keep the red of what happens now out', () {
      for (var place = 0; place < 21; place++) {
        expect(lookAt(place).hue, isNot(baroRed));
      }
    });

    test('follow the published order, never the rank', () {
      final looks = looksOf(['alix', 'basile']);

      expect(looks['alix']?.hue, lookAt(0).hue);
      expect(looks['basile']?.hue, lookAt(1).hue);
    });

    test('write in white on a dark bar, in dark blue on a light one', () {
      final violet = lookAt(6);
      final amber = lookAt(3);
      final lightViolet = lookAt(13);

      expect(violet.ink, baroWhite);
      expect(amber.ink, baroBlue);
      expect(lightViolet.ink, baroBlue);
    });

    test('keep a name off the stripes', () {
      expect(lookAt(0).takesText, isTrue);
      expect(lookAt(7).takesText, isTrue);
      expect(lookAt(14).takesText, isFalse);
    });

    test('draw a line plain, dashed or dotted', () {
      expect(lookAt(0).dash, isNull);
      expect(lookAt(7).dash, [6, 4]);
      expect(lookAt(14).dash, [2, 3]);
    });

    test('a light tint sits between the hue and white', () {
      final look = lookAt(0);

      expect(look.tint, isNot(look.hue));
      expect(look.tint, isNot(baroWhite));
    });
  });

  group('the bar', () {
    Future<void> pumpBar(WidgetTester tester, CandidateLook look) {
      return tester.pumpWidget(
        themed(
          Center(
            child: SizedBox(width: 120, height: 28, child: LookBar(look: look)),
          ),
        ),
      );
    }

    testWidgets('a plain bar is filled with its hue', (tester) async {
      await pumpBar(tester, lookAt(0));

      final box = tester.widget<DecoratedBox>(find.byType(DecoratedBox).last);
      expect((box.decoration as BoxDecoration).color, lookAt(0).hue);
    });

    testWidgets('a light bar is filled with its tint', (tester) async {
      await pumpBar(tester, lookAt(7));

      final box = tester.widget<DecoratedBox>(find.byType(DecoratedBox).last);
      expect((box.decoration as BoxDecoration).color, lookAt(7).tint);
    });

    Finder stripes() => find.descendant(
      of: find.byType(LookBar),
      matching: find.byType(CustomPaint),
    );

    testWidgets('stripes of the hue run over its tint', (tester) async {
      final look = lookAt(14);
      await pumpBar(tester, look);

      expect(
        tester.renderObject(stripes()),
        paints
          ..rect(color: look.tint)
          ..line(color: look.hue),
      );
    });

    testWidgets('stripes are drawn again for a new hue, and only then', (
      tester,
    ) async {
      CustomPainter painter() => tester.widget<CustomPaint>(stripes()).painter!;
      await pumpBar(tester, lookAt(14));
      final first = painter();
      await pumpBar(tester, lookAt(14));
      final same = painter();
      await pumpBar(tester, lookAt(15));
      final other = painter();

      expect(same.shouldRepaint(first), isFalse);
      expect(other.shouldRepaint(same), isTrue);
    });

    testWidgets('a striped bar paints its stripes', (tester) async {
      await pumpBar(tester, lookAt(14));
      await pumpBar(tester, lookAt(15));

      expect(
        find.descendant(
          of: find.byType(LookBar),
          matching: find.byType(CustomPaint),
        ),
        findsOneWidget,
      );
    });
  });
}
