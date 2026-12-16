import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/text_scaling.dart';

void main() {
  // Built at run time, so that equality is really compared.
  LimitedTextScaler limit(double phone) {
    return LimitedTextScaler(TextScaler.linear(phone));
  }

  double scaled(double phone, double fontSize) => limit(phone).scale(fontSize);

  test('ordinary text follows the phone, up to twice its size', () {
    expect(scaled(1.5, 17), closeTo(25.5, 1e-9));
    expect(scaled(2, 17), closeTo(34, 1e-9));
    expect(scaled(3.1, 17), closeTo(34, 1e-9));
    expect(scaled(3.1, 21.9), closeTo(43.8, 1e-9));
  });

  test('a title or a figure grows by a third at most', () {
    expect(scaled(1.2, 36), closeTo(43.2, 1e-9));
    expect(scaled(2, 36), closeTo(46.8, 1e-9));
    expect(scaled(2, 22), closeTo(28.6, 1e-9));
  });

  test('a phone that shrinks the text is followed', () {
    expect(scaled(0.9, 17), closeTo(15.3, 1e-9));
    expect(scaled(0.9, 36), closeTo(32.4, 1e-9));
  });

  test('its factor is the one of the ordinary text', () {
    expect(limit(1.5).textScaleFactor, closeTo(1.5, 1e-9));
  });

  test('two limits of the same phone are equal', () {
    expect(limit(1.5), limit(1.5));
    expect(limit(1.5).hashCode, limit(1.5).hashCode);
    expect(limit(1.5), isNot(limit(2)));
    expect(limit(1.5), isNot(limit(1.5).phone));
  });

  testWidgets('the screens under it get the limit of the phone', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    TextScaler? seen;

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => LimitedTextScaling(child: child!),
        home: Builder(
          builder: (context) {
            seen = MediaQuery.textScalerOf(context);
            return const SizedBox();
          },
        ),
      ),
    );

    expect(seen?.scale(17), closeTo(34, 1e-9));
    expect(seen?.scale(36), closeTo(46.8, 1e-9));
  });
}
