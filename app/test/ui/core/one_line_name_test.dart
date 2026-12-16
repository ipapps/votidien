import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/one_line_name.dart';

import '../../helpers/fixtures.dart';

Widget boxed(double width, Widget child) {
  return themed(
    Scaffold(
      body: Center(
        child: SizedBox(
          width: width,
          child: Row(children: [Expanded(child: child)]),
        ),
      ),
    ),
  );
}

void main() {
  const style = TextStyle(fontSize: 20);

  test('a name splits into first name and family name', () {
    expect(splitName('François Asselineau'), ('François', 'Asselineau'));
    expect(splitName('Dominique de Villepin'), ('Dominique', 'de Villepin'));
    expect(splitName('Jean-Luc Mélenchon'), ('Jean-Luc', 'Mélenchon'));
    expect(splitName(' Alix  Moreau '), ('Alix', 'Moreau'));
    expect(splitName('Alix'), ('Alix', null));
  });

  testWidgets('two lines: the first name over the family name', (
    tester,
  ) async {
    await tester.pumpWidget(
      boxed(120, const TwoLineName('Nicolas Dupont-Aignan', style: style)),
    );

    final first = tester.getRect(find.text('Nicolas'));
    final family = tester.getRect(find.text('Dupont-Aignan'));
    expect(first.bottom, lessThanOrEqualTo(family.top + 0.01));
    expect(find.byType(OneLineName), findsNWidgets(2));
    expect(find.bySemanticsLabel('Nicolas Dupont-Aignan'), findsOneWidget);
  });

  testWidgets('a single word takes one line', (tester) async {
    await tester.pumpWidget(
      boxed(120, const TwoLineName('Alix', style: style)),
    );

    expect(find.byType(OneLineName), findsOneWidget);
  });

  testWidgets('a long name shrinks to one line instead of wrapping', (
    tester,
  ) async {
    await tester.pumpWidget(
      boxed(120, const OneLineName('Nicolas Dupont-Aignan', style: style)),
    );

    final text = tester.widget<Text>(find.text('Nicolas Dupont-Aignan'));
    expect(text.maxLines, 1);
    expect(text.softWrap, isFalse);
    expect(
      tester.getSize(find.byType(FittedBox)).width,
      lessThanOrEqualTo(120),
    );
    expect(tester.getSize(find.byType(FittedBox)).height, lessThan(20));
  });

  testWidgets('a long name keeps the height of a short one', (tester) async {
    await tester.pumpWidget(
      boxed(120, const OneLineName('Nicolas Dupont-Aignan', style: style)),
    );
    final long = tester.getSize(find.byType(OneLineName)).height;

    await tester.pumpWidget(
      boxed(120, const OneLineName('Alix', style: style)),
    );

    expect(long, tester.getSize(find.byType(OneLineName)).height);
  });

  testWidgets('a short name keeps its size, and its height', (tester) async {
    await tester.pumpWidget(
      boxed(400, const OneLineName('Alix', style: style)),
    );

    final text = tester.getSize(find.text('Alix'));
    expect(tester.getSize(find.byType(OneLineName)).height, text.height);
    expect(tester.getSize(find.byType(FittedBox)), text);
  });

  testWidgets('leaves no text measure behind', (tester) async {
    final alive = <Object>{};
    void track(ObjectEvent event) {
      if (event.object is! TextPainter) return;
      switch (event) {
        case ObjectCreated():
          alive.add(event.object);
        case ObjectDisposed():
          alive.remove(event.object);
      }
    }

    FlutterMemoryAllocations.instance.addListener(track);
    addTearDown(() => FlutterMemoryAllocations.instance.removeListener(track));

    await tester.pumpWidget(
      boxed(120, const OneLineName('Nicolas Dupont-Aignan', style: style)),
    );
    await tester.pumpWidget(const SizedBox.shrink());

    expect(alive, isEmpty);
  });
}
