import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/baro_chip.dart';
import 'package:votidien/ui/core/theme.dart';

import '../../helpers/fixtures.dart';

void main() {
  Future<void> pumpChip(
    WidgetTester tester, {
    required bool selected,
    VoidCallback? onTap,
  }) {
    return tester.pumpWidget(
      themed(
        Scaffold(
          body: Center(
            child: BaroChip(
              label: '7 jours',
              selected: selected,
              onTap: onTap ?? () {},
            ),
          ),
        ),
      ),
    );
  }

  Material chipMaterial(WidgetTester tester) {
    return tester.widget<Material>(
      find.descendant(
        of: find.byType(BaroChip),
        matching: find.byType(Material),
      ),
    );
  }

  Color? labelColor(WidgetTester tester) {
    return tester.widget<Text>(find.text('7 jours')).style?.color;
  }

  testWidgets('chosen, it is filled blue with a white label', (tester) async {
    await pumpChip(tester, selected: true);

    final material = chipMaterial(tester);
    expect(material.color, baroBlue);
    expect((material.shape! as StadiumBorder).side.color, baroBlue);
    expect(labelColor(tester), baroWhite);
  });

  testWidgets('not chosen, it is white with a blue label', (tester) async {
    await pumpChip(tester, selected: false);

    final material = chipMaterial(tester);
    expect(material.color, baroWhite);
    expect((material.shape! as StadiumBorder).side.color, baroLine);
    expect(labelColor(tester), baroBlue);
  });

  testWidgets('a screen reader hears a button, and whether it is chosen', (
    tester,
  ) async {
    await pumpChip(tester, selected: true);
    expect(
      tester.getSemantics(find.text('7 jours')),
      isSemantics(label: '7 jours', isButton: true, isSelected: true),
    );

    await pumpChip(tester, selected: false);
    expect(
      tester.getSemantics(find.text('7 jours')),
      isSemantics(label: '7 jours', isButton: true, isSelected: false),
    );
  });

  testWidgets('a tap calls back', (tester) async {
    var taps = 0;
    await pumpChip(tester, selected: false, onTap: () => taps++);

    await tester.tap(find.text('7 jours'));

    expect(taps, 1);
  });
}
