import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/baro_button.dart';
import 'package:votidien/ui/core/theme.dart';

import '../../helpers/fixtures.dart';

void main() {
  Widget screen(Widget child) => themed(Scaffold(body: child));

  ButtonStyle? filledStyle(WidgetTester tester) {
    return tester.widget<FilledButton>(find.byType(FilledButton)).style;
  }

  testWidgets('is full and blue, with white letters', (tester) async {
    await tester.pumpWidget(screen(BaroButton(label: 'Go', onPressed: () {})));

    expect(find.byType(OutlinedButton), findsNothing);
    expect(filledStyle(tester)?.backgroundColor?.resolve({}), baroBlue);
    expect(filledStyle(tester)?.foregroundColor?.resolve({}), baroWhite);
    expect(filledStyle(tester)?.side?.resolve({}), isNull);
  });

  testWidgets('calls back', (tester) async {
    var tapped = 0;
    await tester.pumpWidget(
      screen(BaroButton(label: 'Go', onPressed: () => tapped += 1)),
    );

    await tester.tap(find.text('Go'));

    expect(tapped, 1);
  });

  testWidgets('without a callback, it is disabled', (tester) async {
    await tester.pumpWidget(
      screen(const BaroButton(label: 'Go', onPressed: null)),
    );

    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.enabled, isFalse);
    final disabled = {WidgetState.disabled};
    expect(button.style?.backgroundColor?.resolve(disabled), baroOff);
    expect(button.style?.foregroundColor?.resolve(disabled), baroMuted);
  });

  testWidgets('inverted, it is white with blue letters', (tester) async {
    await tester.pumpWidget(
      screen(BaroButton(label: 'Go', inverted: true, onPressed: () {})),
    );

    expect(filledStyle(tester)?.backgroundColor?.resolve({}), baroWhite);
    expect(filledStyle(tester)?.foregroundColor?.resolve({}), baroBlue);
  });

  testWidgets('live, it is red, on white as on blue', (tester) async {
    for (final inverted in [false, true]) {
      await tester.pumpWidget(
        screen(
          BaroButton(
            label: 'Go',
            live: true,
            inverted: inverted,
            onPressed: () {},
          ),
        ),
      );

      expect(filledStyle(tester)?.backgroundColor?.resolve({}), baroRed);
      expect(filledStyle(tester)?.foregroundColor?.resolve({}), baroWhite);
    }
  });

  testWidgets('a brand dresses it in its own colors', (tester) async {
    final grey = Colors.grey.shade400;
    await tester.pumpWidget(
      screen(
        BaroButton(
          label: 'Go',
          live: true,
          inverted: true,
          brand: BrandColors(fill: baroWhite, text: baroRed, stroke: grey),
          onPressed: () {},
        ),
      ),
    );

    expect(filledStyle(tester)?.backgroundColor?.resolve({}), baroWhite);
    expect(filledStyle(tester)?.foregroundColor?.resolve({}), baroRed);
    expect(filledStyle(tester)?.side?.resolve({}), BorderSide(color: grey));
  });

  group('secondary', () {
    testWidgets('it is only outlined, in blue', (tester) async {
      var tapped = 0;
      await tester.pumpWidget(
        screen(
          BaroButton(
            label: 'Go',
            secondary: true,
            onPressed: () => tapped += 1,
          ),
        ),
      );

      expect(find.byType(FilledButton), findsNothing);
      final style = tester
          .widget<OutlinedButton>(find.byType(OutlinedButton))
          .style;
      expect(style?.side?.resolve({})?.color, baroBlue);
      expect(style?.foregroundColor?.resolve({}), baroBlue);

      await tester.tap(find.text('Go'));
      expect(tapped, 1);
    });

    testWidgets('on the blue panel, it is outlined in white', (tester) async {
      await tester.pumpWidget(
        screen(
          BaroButton(
            label: 'Go',
            secondary: true,
            inverted: true,
            onPressed: () {},
          ),
        ),
      );

      final style = tester
          .widget<OutlinedButton>(find.byType(OutlinedButton))
          .style;
      expect(style?.side?.resolve({})?.color, baroWhite);
      expect(style?.foregroundColor?.resolve({}), baroWhite);
    });
  });

  testWidgets('a caption goes under the label', (tester) async {
    await tester.pumpWidget(
      screen(BaroButton(label: 'Go', caption: 'Sous', onPressed: () {})),
    );

    expect(find.text('Go'), findsOneWidget);
    expect(find.text('Sous'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Sous')).dy,
      greaterThan(tester.getTopLeft(find.text('Go')).dy),
    );
  });

  testWidgets('a logo goes before the label', (tester) async {
    const logo = Key('logo');
    await tester.pumpWidget(
      screen(
        BaroButton(
          label: 'Go',
          logo: const SizedBox.square(key: logo, dimension: 20),
          onPressed: () {},
        ),
      ),
    );

    expect(find.text('Go'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(logo)).dx,
      lessThan(tester.getTopLeft(find.text('Go')).dx),
    );
  });

  group('with large text', () {
    const long = 'Me prévenir à chaque rendez-vous';

    void largeText(WidgetTester tester) {
      tester.view
        ..physicalSize = const Size(320, 568)
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    }

    testWidgets('it is 56 high when its label fits', (tester) async {
      await tester.pumpWidget(
        screen(BaroButton(label: 'Go', onPressed: () {})),
      );

      expect(tester.getSize(find.byType(BaroButton)).height, 56);
    });

    testWidgets('it grows when its label takes two lines', (tester) async {
      largeText(tester);
      await tester.pumpWidget(
        screen(BaroButton(label: long, onPressed: () {})),
      );

      final button = tester.getSize(find.byType(BaroButton)).height;
      final label = tester.getSize(find.text(long)).height;
      expect(label, greaterThan(56));
      expect(button, greaterThanOrEqualTo(label));
    });

    testWidgets('its label and caption keep their size', (tester) async {
      largeText(tester);
      await tester.pumpWidget(
        screen(BaroButton(label: long, caption: 'Sous', onPressed: () {})),
      );

      // Measured on the screen, after any shrinking: 13 points, twice.
      expect(tester.getRect(find.text('Sous')).height, closeTo(26, 0.01));
      expect(
        tester.getSize(find.byType(BaroButton)).height,
        greaterThanOrEqualTo(
          tester.getRect(find.text(long)).height +
              tester.getRect(find.text('Sous')).height,
        ),
      );
    });
  });
}
