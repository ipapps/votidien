import 'package:flutter/foundation.dart';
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

  testWidgets('a text is measured as drawn, at the size the phone asks', (
    tester,
  ) async {
    late Size wide;
    late Size narrow;
    late Size usual;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2)),
        child: Builder(
          builder: (context) {
            const style = TextStyle(fontSize: 10);
            wide = textSize(context, 'ab cd', style);
            narrow = textSize(context, 'ab cd', style, maxWidth: 50);
            usual = textSize(
              context,
              'ab cd',
              style,
              textScaler: TextScaler.noScaling,
            );
            return const SizedBox();
          },
        ),
      ),
    );

    expect(wide, const Size(100, 20));
    expect(narrow, const Size(40, 40));
    expect(usual, const Size(50, 10));
  });

  testWidgets('lets go of what it measured with', (tester) async {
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
    await tester.pumpWidget(
      Builder(
        builder: (context) {
          textSize(context, 'abc', const TextStyle());
          return const SizedBox();
        },
      ),
    );

    expect(created, isNotEmpty);
    expect(created.difference(disposed), isEmpty);
  });

  group('a text of whole words', () {
    Future<void> show(WidgetTester tester, String text, double width) {
      return tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: WholeWordsText(
                  text,
                  style: const TextStyle(fontSize: 10),
                ),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('takes the size the phone asks while its words fit', (
      tester,
    ) async {
      await show(tester, 'ab cd', 50);

      expect(
        tester.widget<Text>(find.text('ab cd')).textScaler?.scale(10),
        20,
      );
      expect(tester.getSize(find.text('ab cd')).height, 40);
    });

    testWidgets('shrinks until its longest word fits a line', (tester) async {
      await show(tester, 'ab abcdefgh', 80);

      // Eight letters of 20 would take 160: half the size takes 80.
      expect(
        tester.widget<Text>(find.text('ab abcdefgh')).textScaler?.scale(10),
        10,
      );
      expect(tester.getSize(find.text('ab abcdefgh')).width, 80);
    });
  });
}
